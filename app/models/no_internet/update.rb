# frozen_string_literal: true

module NoInternet
  # What a computer sent when the internet came back: its log of actions and the tournament as it ended there. One row
  # per version of a log, so the same one sent twice is the same row. The work is done in the background
  # (UpdateJob) and the page follows `state`:
  #
  #   checking   looking whether it fits, writing nothing
  #   ready      it fits: the person says "update now"            -> updating
  #   up_to_date the site has all of it already
  #   further    the site was brought all of it before and the tournament went on there: nothing here is newer
  #   changed    the site is not as the computer left it          -> writing (this computer) or kept_site
  #   different  the site would make other tables                 -> writing (this computer) or kept_site
  #   updating, writing   being written, whole or not at all
  #   done       the site has it
  #   kept_site  the person kept the site's version; nothing written
  #   failed     a fault of ours; nothing written, it can be tried again
  #
  # It ends the event's hold only when the hold is of the computer that made the log, or of none (a phone). While
  # another computer runs the event this one is compared and no more, until a person takes the event back.
  class Update < ApplicationRecord # rubocop:disable Metrics/ClassLength -- one short method per step
    # The step asked for does not follow from the state it is in.
    class NotNow < StandardError; end

    WORKING = %w[checking updating writing].freeze
    CONFLICTS = %w[changed different].freeze
    OVER = %w[up_to_date further done kept_site].freeze
    STATES = [*WORKING, "ready", *CONFLICTS, *OVER, "failed"].freeze
    # A job with no answer for this long is taken for lost.
    LOST_AFTER = 20.seconds
    # The logs, with the players' names in the saved version, are deleted this long after their last change.
    KEPT_FOR = 30.days

    belongs_to :event
    belongs_to :user, optional: true

    validates :state, inclusion: { in: STATES }

    # The row of this log, checked (again) unless the site has it still or it is being worked on. After "keep the
    # site" it may be sent again: the person can change their mind.
    def self.receive(event, log:, played:, by:)
      row = { event_id: event.id, log_id: log.id, actions_count: log.size, digest: log.digest }
      update = find_by(row) || create!(**row, user: by, log: log.data, played: played.data, state: "checking")
      update.check_again(by: by) unless update.settled?(by: by)
      update
    rescue ActiveRecord::RecordNotUnique # sent twice at the same moment
      retry
    end

    # The list the site took last: its id, how many actions and the code after them. nil without one.
    def self.last_brought(event)
      row = where(event: event).where.not(applied_at: nil).order(:applied_at)
      log_id, actions, code = row.reverse_order.pick(:log_id, :actions_count, Arel.sql("log ->> 'end'"))
      log_id && { log_id: log_id, actions: actions, end: code }
    end

    def self.purge = where(updated_at: ..KEPT_FOR.ago).delete_all

    def working? = state.in?(WORKING)

    # The site may have changed since: looked at again from the start.
    def check_again(by:) = step!("checking", from: STATES, by: by, busy: true)

    # Brought before and still there: nothing to do but let the event go, if this computer asked for it again. False
    # when the site has changed since, to be looked at like any other.
    def settled?(by:)
      return false unless state == "done"

      freed = nil
      still_there = event.with_lock { there?.tap { |there| freed = let_go(by) if there } }
      refresh_pages if freed
      still_there
    end

    # The hold of another computer: only taking the event back gives this one its choices again.
    def taken_by = Hold.of_another(event, log["laptop"])

    # The person's answers. Each is one of what #choices offered.
    def apply!(by:) = answer!("updating", from: %w[ready], by: by)
    def use_this_computer!(by:) = answer!("writing", from: report["blocked"] ? [] : CONFLICTS, by: by)

    def keep_site!(by:) # rubocop:disable Metrics/AbcSize,Metrics/MethodLength -- one transaction
      event.with_lock do
        with_lock do
          next if state == "kept_site"
          raise NotNow unless state.in?([*CONFLICTS, "failed"])

          not_taken!
          update!(state: "kept_site", user: by)
          hold = Hold.release(event, reason: "kept_site", by: by)
          Audit.record(:emergency_site_kept, actor: by, subject: self, event: event, number: hold&.number,
                                             actions: report.fetch("left", actions_count))
        end
      end
      refresh_pages
    end

    # What the person may press now.
    def choices
      offered =
        case state
        when "ready" then %w[apply]
        when *CONFLICTS then report["blocked"] ? %w[keep_site] : %w[use_this_computer keep_site]
        when "failed" then %w[check keep_site]
        else []
        end
      offered.any? && taken_by ? offered & %w[check] : offered
    end

    # Queued again when its job was lost (a restart). Were it only slow, the second leaves at once (#alone).
    def revive
      return unless working?

      now = Time.current
      lost = rows_of_this.where(state: WORKING, queued_at: ..(now - LOST_AFTER))
      UpdateJob.perform_later(self) if lost.update_all(queued_at: now) == 1 # rubocop:disable Rails/SkipsModelValidations
    end

    # UpdateJob: does what the state asks for. Two jobs of one row do it once.
    def work
      alone do
        reload # another job may have done it between this one's start and now
        held = report["held"]
        { "checking" => :look, "updating" => :bring, "writing" => :write_as_played }[state]&.then { |name| send(name) }
      rescue StandardError
        # Nothing was written.
        rows_of_this.where(state: WORKING).update_all(state: "failed", updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
        raise
      ensure
        stop_holding(held) if held
      end
    end

    # Whether the other's list is the beginning of this one.
    def goes_on_from?(other)
      [log["base"], *log["actions"].pluck("fingerprint")][other.actions_count] == other.log["end"]
    end

    # The number of this row's lock in the database (#alone).
    def lock_number = Digest::SHA256.digest("#{self.class.table_name}/#{id}").unpack1("q>")

    private

    def rows_of_this = self.class.where(id: id)

    # Runs the block unless another job is at it: that one leaves its thread to the other events instead of waiting to
    # do the same again. The database frees the lock of a job that was killed.
    def alone
      self.class.with_connection do |connection|
        next unless connection.get_advisory_lock(lock_number)

        begin
          yield
        ensure
          connection.release_advisory_lock(lock_number)
        end
      end
    end

    # An answer that writes on the site: for the job, once more, inside the transaction. From here until the job is over
    # nobody else changes the event: what is pressed meanwhile would wait for the writing and land on top of it.
    # report["held"]: the number of the hold made only for that.
    def answer!(to, from:, by:)
      event.with_lock do
        not_taken!
        next unless step!(to, from: from, by: by)

        held = Hold.take_to_write(event, by: by, laptop: log["laptop"])
        update!(report: report.merge("held" => held.number)) if held
      end
    end

    # Written, it was given back with the rest; otherwise the event is as it was before the answer.
    def stop_holding(number)
      mine = { event: event, number: number }
      hold = event.with_lock { Hold.release(event, reason: "left", by: user) if Hold.standing.exists?(mine) }
      refresh_pages if hold
    end

    def not_taken! = taken_by && raise(Hold::Taken)

    # Whether it was a step: not when pressed twice.
    def step!(to, from:, by:, busy: false)
      started =
        with_lock do
          # Pressed twice. (A new row is "checking" too, but was never queued.)
          next false if working? && queued_at && (busy || state == to)
          raise NotNow unless state.in?(from)

          update!(state: to, user: by, queued_at: Time.current)
        end
      ActiveRecord.after_all_transactions_commit { UpdateJob.perform_later(self) } if started
      started
    end

    # The log and the end of it as they were accepted, read again as strictly.
    def parsed_log = @parsed_log ||= Log.new(log, event_id: event_id)
    def parsed_played = @parsed_played ||= Played.new(played, code: parsed_log.end)

    # How many of these actions an earlier version of the same log brought.
    def done_before
      earlier = self.class.where(event_id: event_id, log_id: log_id, actions_count: ..actions_count)
      earlier.where.not(applied_at: nil).maximum(:actions_count)
    end

    def replay = Replay.new(event_id, log: parsed_log, played: parsed_played, by: user, done: done_before)

    def look
      outcome = replay.check
      freed =
        event.with_lock do
          with_lock { record(outcome) if state == "checking" }
          let_go(user) if state.in?(%w[up_to_date further])
        end
      refresh_pages if freed
    end

    # Whether the site is as this list, or a longer one that brought it too, left it.
    def there?
      now = Fingerprint.of(event)
      brought.any? { |other| other.log["end"] == now }
    end

    # The updates that put all of this list on the site.
    def brought
      rows = self.class.where(event_id: event_id, log_id: log_id, actions_count: actions_count..)
      rows.where.not(applied_at: nil).select { |other| other.goes_on_from?(self) }
    end

    # Brought before, and every round that was out here is still there with the same people at the same tables: what
    # differs was done on the site afterwards. When a round was undone there, a person looks at both.
    def gone_on?
      there = Fingerprint.data(event)["rounds"].index_by { |round| round["number"] }
      out = parsed_played.rounds.select { |round| round["published"] }
      out.all? { |round| same_or_later?(round, there[round["number"]]) }
    end

    def same_or_later?(round, now)
      now && now["tables"] == round["tables"] && (now["closed"] || !round["closed"])
    end

    # Set from a phone after the site had all of this: the internet went once more, and that is not about this list.
    def held_since?
      hold = Hold.standing.find_by(event: event, laptop: nil)
      hold && brought.filter_map(&:applied_at).max&.before?(hold.taken_at)
    end

    # The site has all of it without anything being written: the computer that sent it holds the event no more. The
    # event is locked. True when there was a hold to end.
    def let_go(by)
      return if !event.no_internet_held? || taken_by || held_since?

      Hold.release(event, reason: "updated", by: by)
      note_down(by, actions: 0, as_played: false)
      true
    end

    # A tried one that fits is "ready"; the report keeps what the page says ("brought": the site had all of it once).
    def record(outcome, state: outcome.state)
      had = state.in?(["ready", *CONFLICTS]) && brought.any?
      state = "further" if had && state == "changed" && gone_on?
      # The site has all of it, whoever put it there: from here on it can only go further.
      self.applied_at ||= Time.current if state == "up_to_date"
      update!(state: state, site_fingerprint: outcome.fingerprint, report: report_of(outcome, state, had))
    end

    def report_of(outcome, state, had)
      problem = blocked if state.in?(CONFLICTS)
      report = Report.of(outcome, log: parsed_log, blocked: problem)
      had ? { **report, "brought" => true } : report
    end

    # Why the computer's version cannot take the site's place, or nil.
    def blocked = parsed_played.problem(event.reload, Fingerprint.data(event))

    def bring # rubocop:disable Metrics/AbcSize,Metrics/MethodLength -- one transaction
      outcome =
        replay.call do |fits|
          still!("updating")
          record(fits, state: fits.ready? ? "done" : "up_to_date")
          next let_go(user) unless fits.ready?

          finish(from: fits.position)
          Hold.release(event, reason: "updated", by: user)
        end
      # Changed since it was checked, or other tables after all: shown to the person.
      with_lock { record(outcome) if state == "updating" } if outcome.state.in?(CONFLICTS)
      refresh_pages unless outcome.state.in?(CONFLICTS)
    rescue Hold::Taken
      look_again("updating")
    end

    def write_as_played
      keep = KeepAsPlayed.new(event_id, log: parsed_log, played: parsed_played, by: user, seen: site_fingerprint)
      keep.call do |written|
        still!("writing")
        update!(state: "done", site_before: written.site_before)
        finish(from: 0, as_played: true)
        Hold.release(event, reason: "updated", by: user)
      end
      refresh_pages
    rescue KeepAsPlayed::Impossible, Hold::Taken
      look_again("writing")
    end

    # The site moved on after the person answered, or another computer took the event: shown first as it is now.
    def look_again(from)
      reload
      with_lock { update!(state: "checking") if state == from }
      look
    end

    # Answered otherwise meanwhile: this one leaves nothing. The event is locked: nobody takes it from here on.
    def still!(expected)
      reload(lock: true)
      raise ActiveRecord::Rollback unless state == expected

      not_taken!
    end

    def finish(from:, as_played: false)
      update!(applied_at: Time.current)
      note_down(user, actions: actions_count - from, as_played: as_played)
    end

    def note_down(by, **what) = Audit.record(:updated_from_emergency, actor: by, subject: self, event: event, **what)
    def refresh_pages = NoInternet.refresh_pages(event_id)
  end
end
