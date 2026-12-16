# frozen_string_literal: true

# What happened in the events someone runs or works, over the last day (owner, 2026-12-13, Organizer mode's
# dashboard): registrations, the waiting list, drops (one line per event with the count and the latest time), rounds
# started and closed, tables reported per round; newest first, SHOWN at most. Plus the dashboard's counters. Read only,
# from the events' own rows: nothing is stored for it. A league's games are its one game round, so its rounds are not
# lines; its tables reported are ("N games finished"). A line cleared by its X (or every line, by Dismiss all) shows
# again only for what happened after (ActivityDismissal): its count starts again from there.
class OrganizerActivity
  WINDOW = 24.hours
  SHOWN = 8
  # finished and canceled carry the same integers in Tournament's and League's state enums.
  DONE_STATES = Tournament.states.values_at("finished", "canceled").freeze

  Item =
    Data.define(:kind, :event, :at, :count, :round) do
      def league? = event.is_a?(League)

      # What a dismissal of this line is stored under: the kind, the event and the round (0 for registrations).
      def key = OrganizerActivity.key(kind, event.id, round)

      # The filter a line belongs to: registrations, rounds or results.
      def group = OrganizerActivity::GROUPS.fetch(kind)
    end

  KINDS = %i[registered waitlisted dropped round_started round_closed results].freeze
  GROUPS = { registered: :players, waitlisted: :players, dropped: :players,
             round_started: :rounds, round_closed: :rounds, results: :results }.freeze

  def self.uuid?(text) = text.to_s.match?(/\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/)

  def self.key(kind, event_id, round) = "#{kind}:#{event_id}:#{round.to_i}"

  def initialize(user, now: Time.current)
    @user = user
    @now = now
    @window_start = now - WINDOW
    @dismissed = ActivityDismissal.times_for(user, @window_start)
    @since = [@window_start, @dismissed[ActivityDismissal::ALL]].compact.max
  end

  # A dismissal's key names a kind of line and one of the viewer's events (the X of someone else's event is refused).
  def self.valid_key?(user, key)
    kind, event_id, round = key.to_s.split(":")
    return false unless KINDS.map(&:to_s).include?(kind) && round.to_s.match?(/\A\d+\z/) && uuid?(event_id)

    new(user).events.exists?(id: event_id)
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

  # The dismissal keys of every line of one filter group (:players, :rounds, :results), past the SHOWN too: Dismiss
  # all on that filter clears them all, so none moves up in their place (owner, 2026-12-16).
  def keys_of(group)
    (entries + rounds + results).filter_map do |kind, event_id, _, _, round|
      self.class.key(kind, event_id, round) if GROUPS.fetch(kind) == group
    end
  end

  def counters
    {
      live: live_count,
      registrations: EventParticipant.where(event_id: events.select(:id), created_at: @window_start..@now).count,
      this_month: events.where(start_time: @now.all_month).where.not(state: DONE_STATES.last).count
    }
  end

  def events = Event.where(type: kinds).staffed_by(@user)

  private

  def newest_rows = (entries + rounds + results).sort_by { |row| row[2] }.reverse.first(SHOWN)

  def kinds = Features.on?(:leagues) ? %w[Tournament League] : %w[Tournament]

  # When a line was last cleared (by its X or Dismiss all): only what happened after counts.
  def cleared_at(kind, event_id, round) = [@since, @dismissed[self.class.key(kind, event_id, round)]].compact.max

  def after_cleared?(kind, event_id, round, at) = at > cleared_at(kind, event_id, round)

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

  # One line per event: how many since the line was last cleared, and the latest time.
  def grouped(kind, scope, column)
    scope.pluck(:event_id, column).group_by(&:first).filter_map do |event_id, pairs|
      times = pairs.map(&:last).select { |at| after_cleared?(kind, event_id, nil, at) }
      [kind, event_id, times.max, times.size, nil] if times.any?
    end
  end

  def rounds
    scope = Round.where(event_id: events.select(:id)).where.not(type: "LeagueGameRound")
    round_rows(scope, :started_at, :round_started) + round_rows(scope, :finished_at, :round_closed)
  end

  def round_rows(scope, column, kind)
    scope.where(column => @since..@now).pluck(:event_id, column, :number).filter_map do |event_id, at, number|
      [kind, event_id, at, nil, number] if after_cleared?(kind, event_id, number, at)
    end
  end

  # Tables with a result in the last day, per round: the distinct pods of the results written since the line was last
  # cleared.
  def results
    result_rows.group_by { |event_id, number, _, _| [event_id, number] }.filter_map do |(event_id, number), found|
      kept = found.select { |*, at| after_cleared?(:results, event_id, number, at) }
      [:results, event_id, kept.map(&:last).max, kept.map { |row| row[2] }.uniq.size, number] if kept.any?
    end
  end

  def result_rows
    Result.current.where(created_at: @since..@now)
      .joins(:round).where(rounds: { event_id: events.select(:id) })
      .joins("JOIN seatings ON seatings.event_participant_id = results.event_participant_id")
      .joins("JOIN pods ON pods.id = seatings.pod_id AND pods.round_id = results.round_id")
      .distinct.pluck("rounds.event_id", "rounds.number", "pods.id", "results.created_at")
  end
end
