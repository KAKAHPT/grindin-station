# frozen_string_literal: true

module NoInternet
  # The way back: does on the site what the organizer did without internet, in order. Where to begin is not kept
  # anywhere: the site's own code (Fingerprint) is looked for in the log, so the same log twice, or a longer one later,
  # doubles nothing. After each action that makes or remakes tables the site must be exactly as the computer was, or
  # nothing at all is written.
  class Replay
    # state: "ready" (what is left was tried and fits; written if asked), "up_to_date", "changed" (the site is not any
    # version the computer had) or "different" (the site made other tables, or refused an action).
    Outcome =
      Data.define(:state, :position, :differences, :overruled, :fingerprint) do
        def ready? = state == "ready"
      end

    # Of the database at that moment, and gone the next time: not a word about the action.
    PASSING = [ActiveRecord::TransactionRollbackError, ActiveRecord::ConnectionNotEstablished,
               ActiveRecord::QueryAborted, ActiveRecord::LockWaitTimeout].freeze
    MAKES_TABLES = %w[close cut undo_round drop undo_drop].freeze

    # done: how many actions of this log an earlier update already brought, when one did.
    def initialize(event_id, log:, played:, by:, done: nil)
      @event_id = event_id
      @log = log
      @played = played
      @by = by
      @done = done
    end

    # Tries it all and writes nothing.
    def check = reporting { SiteWrite.call(@event_id, keep: false) { run } }

    # Writes everything or nothing. The block, still inside, gets an outcome that is ready or up to date.
    def call
      outcome = nil
      reporting do
        SiteWrite.call(@event_id, keep: true) do
          outcome = run
          # A log that does not fit undoes what it wrote so far; the block's own writes stay with the rest.
          raise ActiveRecord::Rollback if outcome.state == "different"

          yield outcome unless outcome.state == "changed"
        end
      end
      outcome
    end

    private

    # A fault of ours met on the way, once nothing is left of the try: written inside it, the report would go with it.
    def reporting
      @fault = nil
      yield.tap { Rails.error.report(@fault, handled: true, context: { job: self.class.name }) if @fault }
    end

    def run
      event = Tournament.find(@event_id)
      site = Fingerprint.data(event)
      @code = Fingerprint.digest(site)
      position = position_of(@code)
      if position.nil? || !NoInternet.fits?(event)
        return outcome("changed", differences: Compare.new(event, site: site, computer: @played.data).all)
      end

      position == @log.size ? outcome("up_to_date", position: position) : bring(event, position)
    end

    # The first place that fits, unless an earlier update of this log says which (a player dropped and brought back
    # leaves the tournament as it was).
    def position_of(code)
      places = @log.fingerprints.each_index.select { |index| @log.fingerprints[index] == code }
      places.include?(@done) ? @done : places.first
    end

    def bring(event, position) # rubocop:disable Metrics/AbcSize
      actions = SiteActions.new(@event_id, by: @by)
      times = @log.times(from: latest_hour(event))
      @log.actions.each.with_index.drop(position).each do |action, index|
        refusal = refusal_of(actions, action, times[index])
        return different(position, [refusal]) if refusal
        next unless MAKES_TABLES.include?(action["do"]) || index == @log.size - 1

        data = Fingerprint.data(event)
        return different(position, seats(event, data, action)) unless Fingerprint.digest(data) == action["fingerprint"]
      end
      outcome("ready", position: position, overruled: actions.overruled)
    end

    # A fault of ours is told like a refusal: it would come back at every try, and the person must still be able to
    # choose one of the two versions.
    def refusal_of(actions, action, time)
      actions.call(action, time)
      nil
    rescue *PASSING
      raise
    rescue StandardError => e
      @fault = e if SiteActions::REFUSALS.none? { |kind| e.is_a?(kind) }
      Rails.logger.info("Emergency mode: action #{action['n']} (#{action['do']}) refused: #{e.class}: #{e.message}")
      { "kind" => "refused", **action.slice("do", "round", "table") }
    end

    # The tables that came out other; without one (the difference is elsewhere), the round it was found in.
    def seats(event, data, action)
      Compare.new(event, site: data, computer: @played.data).seats.presence ||
        [{ "kind" => "round", "round" => data["rounds"].last&.fetch("number"), "do" => action["do"] }]
    end

    def latest_hour(event)
      event.rounds.flat_map { |round| [round.started_at, round.finished_at] }.compact.max || event.created_at
    end

    def different(position, differences) = outcome("different", position: position, differences: differences)

    def outcome(state, position: nil, differences: [], overruled: [])
      Outcome.new(state: state, position: position, differences: differences, overruled: overruled, fingerprint: @code)
    end
  end
end
