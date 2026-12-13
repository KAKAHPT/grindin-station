# frozen_string_literal: true

# What happened in the events someone runs or works, over the last day (owner, 2026-12-13, Organizer mode's
# dashboard): registrations, the waiting list, drops (one line per event with the count and the latest time), rounds
# started and closed, tables reported per round; newest first, SHOWN at most. Plus the dashboard's counters. Read only,
# from the events' own rows: nothing is stored for it. A league's games are its one game round, so its rounds are not
# lines; its tables reported are ("N games finished").
class OrganizerActivity
  WINDOW = 24.hours
  SHOWN = 8
  # finished and canceled carry the same integers in Tournament's and League's state enums.
  DONE_STATES = Tournament.states.values_at("finished", "canceled").freeze

  Item =
    Data.define(:kind, :event, :at, :count, :round) do
      def league? = event.is_a?(League)

      # The filter a line belongs to on a phone: registrations, rounds or results.
      def group
        { registered: :players, waitlisted: :players, dropped: :players,
          round_started: :rounds, round_closed: :rounds, results: :results }.fetch(kind)
      end
    end

  def initialize(user, now: Time.current)
    @user = user
    @now = now
    @since = now - WINDOW
  end

  # Rows are read as [kind, event_id, at, count, round]; the events of the lines kept are loaded in one query.
  def items
    @items ||=
      begin
        rows = newest_rows
        events = Event.where(id: rows.pluck(1)).index_by(&:id)
        rows.map do |kind, event_id, at, count, round|
          Item.new(kind: kind, event: events.fetch(event_id), at: at, count: count, round: round)
        end
      end
  end

  def counters
    {
      live: live_count,
      registrations: EventParticipant.where(event_id: events.select(:id), created_at: @since..@now).count,
      this_month: events.where(start_time: @now.all_month).where.not(state: DONE_STATES.last).count
    }
  end

  private

  def newest_rows = (entries + rounds + results).sort_by { |row| row[2] }.reverse.first(SHOWN)

  def kinds = Features.on?(:leagues) ? %w[Tournament League] : %w[Tournament]

  def events = Event.where(type: kinds).staffed_by(@user)

  def live_count
    count = Tournament.staffed_by(@user).where(state: %w[swiss single_elimination]).count
    count += League.staffed_by(@user).where(state: %w[play closing finals]).count if Features.on?(:leagues)
    count
  end

  # Registrations (not on the waiting list), waiting-list entries and drops: each a line per event.
  def entries
    scope = EventParticipant.where(event_id: events.select(:id))
    joined = scope.where(created_at: @since..@now)
    [
      grouped(:registered, joined.where(waitlisted: false), :created_at),
      grouped(:waitlisted, joined.where(waitlisted: true), :created_at),
      grouped(:dropped, scope.where(dropped_at: @since..@now), :dropped_at)
    ].flatten(1)
  end

  def grouped(kind, scope, column)
    rows = scope.group(:event_id).pluck(:event_id, Arel.sql("COUNT(*)"), EventParticipant.arel_table[column].maximum)
    rows.map { |event_id, count, at| [kind, event_id, at, count, nil] }
  end

  def rounds
    scope = Round.where(event_id: events.select(:id)).where.not(type: "LeagueGameRound")
    started = scope.where(started_at: @since..@now).pluck(:event_id, :started_at, :number)
    closed = scope.where(finished_at: @since..@now).pluck(:event_id, :finished_at, :number)
    started.map { |event_id, at, number| [:round_started, event_id, at, nil, number] } +
      closed.map { |event_id, at, number| [:round_closed, event_id, at, nil, number] }
  end

  # Tables with a result in the last day, per round: the distinct pods of the results written then.
  def results
    rows = Result.current.where(created_at: @since..@now)
      .joins(:round).where(rounds: { event_id: events.select(:id) })
      .joins("JOIN seatings ON seatings.event_participant_id = results.event_participant_id")
      .joins("JOIN pods ON pods.id = seatings.pod_id AND pods.round_id = results.round_id")
      .group("rounds.id", "rounds.event_id", "rounds.number")
      .pluck("rounds.event_id", "rounds.number", Arel.sql("COUNT(DISTINCT pods.id)"),
             Arel.sql("MAX(results.created_at)"))
    rows.map { |event_id, number, count, at| [:results, event_id, at, count, number] }
  end
end
