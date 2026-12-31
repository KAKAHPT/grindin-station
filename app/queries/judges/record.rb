# frozen_string_literal: true

module Judges
  # The numbers of a judge's profile view (judge profile phase 1, 2026-12-09), from the events where the person is
  # a judge on the staff and that have started (a draft or an open registration was never judged). Totals cover
  # every such event; `year` narrows only the list of events.
  class Record
    TOURNAMENT_STARTED = %w[swiss single_elimination finished].freeze
    LEAGUE_STARTED = %w[play finals closing closed finished].freeze
    PENALTIES = %w[warning game_loss match_loss disqualification].freeze
    # A call closed straight from open has its two times a few microseconds apart: not a ruling.
    SHORTEST_RULING = 1
    LONGEST_RULING = 3600
    RULING = "EXTRACT(EPOCH FROM closed_at - COALESCE(asked_at, acknowledged_at))"
    CAPPED = "LEAST(#{RULING}, #{LONGEST_RULING})".freeze

    Row = Data.define(:event, :head_judge, :players)
    Result = Data.define(:events, :years, :events_count, :head_judge_count, :calls_resolved, :ruling_seconds,
                         :average_ruling_seconds, :longest_ruling_seconds, :extra_time_minutes, :penalties,
                         :penalties_total, :penalties_from_audit, :results_corrected, :rounds_closed,
                         :largest_event, :since, :organizers_count, :countries, :plays, :tournaments_count,
                         :leagues_count, :months)

    def self.call(user, year: nil) = new(user).call(year)

    # { user id => [events judged, of them as head judge] } of several judges at once, started events only.
    def self.counts(user_ids)
      rows = EventStaff.judges.where(user_id: user_ids, event_id: started_events.select(:id))
        .group(:user_id, :head_judge).count
      rows.each_with_object({}) do |((user_id, head), count), all|
        events, heads = all.fetch(user_id, [0, 0])
        all[user_id] = [events + count, heads + (head ? count : 0)]
      end
    end

    def self.started_events
      Event.shown.where(type: "Tournament", state: Tournament.states.values_at(*TOURNAMENT_STARTED))
        .or(Event.shown.where(type: "League", state: League.states.values_at(*LEAGUE_STARTED)))
    end

    def initialize(user)
      @user = user
    end

    def call(year) # rubocop:disable Metrics/AbcSize -- one Result from the figure groups below
      rows = judged_rows
      ids = rows.map { |row| row.event.id }
      Result.new(events: in_year(rows, year), years: rows.filter_map { |row| row.event.start_time&.year }.uniq,
                 **event_figures(rows), **place_figures(rows.map(&:event)), months: months(rows),
                 **ruling_figures(ids), **penalty_figures(ids), **audit_figures(ids))
    end

    private

    # Newest first, each with the head judge mark and its players (waiting list out, dropped players in). A running
    # event of a suspended organizer is off the public site, so it is left out (its link would be a 404).
    def judged_rows # rubocop:disable Metrics/AbcSize -- two queries and the rows built from them
      staff =
        EventStaff.judges.where(user_id: @user.id, event_id: started_events.select(:id))
          .includes(event: :event_organizer).reject { |row| row.event.hidden_from_public? }
      players = EventParticipant.counts(staff.map(&:event_id))
      rows =
        staff.map do |row|
          Row.new(event: row.event, head_judge: row.head_judge, players: players.fetch(row.event_id, 0))
        end
      rows.sort_by { |row| row.event.start_time || Time.zone.at(0) }.reverse
    end

    def started_events = self.class.started_events

    def in_year(rows, year)
      year ? rows.select { |row| row.event.start_time&.year == year } : rows
    end

    def event_figures(rows)
      events = rows.map(&:event)
      { events_count: rows.size, head_judge_count: rows.count(&:head_judge), largest_event: rows.map(&:players).max,
        tournaments_count: events.count { |event| event.is_a?(Tournament) },
        leagues_count: events.count { |event| event.is_a?(League) } }
    end

    def place_figures(events)
      { since: events.filter_map(&:start_time).min&.to_date,
        organizers_count: events.map(&:event_organizer_id).uniq.size,
        countries: events.filter_map(&:country).tally, plays: events.grep(Tournament).map(&:play).tally }
    end

    # The bar of events per month (Profiles::Months), gold = head judge.
    def months(rows)
      dated = rows.select { |row| row.event.start_time }
      Profiles::Months.of(dated.map { |row| [row.event.start_time.to_date, row.head_judge, row.event.name] })
    end

    # The calls this judge closed on those events: closed_at − acknowledged_at (asked_at, for a call passed on to them),
    # under a second left out, an hour at most.
    def ruling_figures(ids)
      calls = JudgeCall.closed.where(event_id: ids, acknowledged_by_user_id: @user.id)
      count, total, longest = calls.where(Arel.sql("#{RULING} >= #{SHORTEST_RULING}"))
        .pick(Arel.sql("COUNT(*)"), Arel.sql("SUM(#{CAPPED})"), Arel.sql("MAX(#{CAPPED})"))
      { calls_resolved: count, ruling_seconds: total.to_i,
        average_ruling_seconds: (total.to_i / count if count.positive?), longest_ruling_seconds: longest&.to_i,
        extra_time_minutes: calls.sum(:time_given) }
    end

    # Penalties this judge gave: rows that record the judge, plus older rows (before given_by existed) known from
    # the audit. A removed infraction is gone from the table, so it is not counted. priority_skip has no card.
    def penalty_figures(ids)
      recorded = Infraction.where(event_id: ids, given_by_user_id: @user.id).group(:penalty).count
      older = older_penalties(ids)
      penalties = PENALTIES.index_with { |penalty| recorded[penalty].to_i + older[penalty].to_i }
      { penalties: penalties, penalties_total: penalties.values.sum,
        penalties_from_audit: older.values.sum.positive? }
    end

    def older_penalties(ids)
      audited = AuditEvent.where(action: "infraction_added", actor_user_id: @user.id, subject_type: "Infraction")
      Infraction.where(event_id: ids, given_by_user_id: nil, id: audited.select(:subject_id)).group(:penalty).count
    end

    def audit_figures(ids)
      counts = AuditEvent.where(actor_user_id: @user.id, event_id: ids, action: %w[result_corrected round_closed])
        .group(:action).count
      { results_corrected: counts.fetch("result_corrected", 0), rounds_closed: counts.fetch("round_closed", 0) }
    end
  end
end
