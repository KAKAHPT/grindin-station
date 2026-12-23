# frozen_string_literal: true

module Admin
  # The /admin Overview numbers (spec M9 §4). Each block is cached for 60 seconds.
  class Overview
    TTL = 60.seconds
    WEEKS = 12
    MONTHS = 12

    People = Data.define(:players, :new_users, :organizers, :admins, :signups_per_week)
    Events = Data.define(:by_state, :by_format, :per_month, :average_players)
    Errors = Data.define(:unresolved, :last_day, :csp_week, :rate_limited_week)
    Now = Data.define(:accounts, :accounts_week, :registrations_week, :open_events, :running, :failed_sign_ins)
    Result = Data.define(:now, :people, :events, :health, :errors, :upcoming)
    UPCOMING = 8

    def self.call = new.call

    # The starts of the last `size` weeks or months, oldest first.
    def self.period_starts(unit, size)
      (0...size).map { |ago| (Time.current - ago.public_send(unit)).public_send(:"beginning_of_#{unit}") }.reverse
    end

    def call
      Result.new(now: cached(:now) { now }, people: cached(:people) { people }, events: cached(:events) { events },
                 health: cached(:health) { Health.call }, errors: cached(:errors) { errors },
                 upcoming: Event.load_players_counts(cached(:upcoming) { upcoming }))
    end

    # Counts per week or month for the last `size` periods, oldest first (empty periods are 0).
    # Admin::Summary (the JARVIS feed) reads the same buckets.
    def buckets(model, column, unit, size)
      starts = self.class.period_starts(unit, size)
      counts = period_counts(model.where(column => starts.first..), "#{model.table_name}.#{column}", unit)
      starts.map { |start| counts.fetch(start, 0) }
    end

    private

    # The blocks are Data objects and event records: when one changes shape (a new column of events too), bump the
    # version, or a copy cached before a deploy is read into the new class and the Overview fails for a minute.
    def cached(block, &compute)
      Rails.cache.fetch("admin/overview/v3/#{block}", expires_in: TTL, &compute)
    end

    # The top row: what moved this week (what waits for the admin is Admin::Waiting).
    def now
      week = (7.days.ago..)
      Now.new(accounts: User.count, accounts_week: User.where(created_at: week).count,
              registrations_week: EventParticipant.where(created_at: week).count,
              open_events: Tournament.where(state: :registration_open).count, running: running,
              failed_sign_ins: failed_sign_ins)
    end

    # Tournaments in the swiss or the cut and leagues in play or finals (the same two numbers in both enums).
    def running = Event.where(state: Tournament.states.values_at("swiss", "single_elimination")).count

    def failed_sign_ins = AuditEvent.for_action("sign_in_failed").where(created_at: 24.hours.ago..).count

    # The next events by date that are neither drafts, canceled nor over.
    def upcoming
      Event.where.not(state: [*Event::HIDDEN_STATES, "finished"].map { |state| Tournament.states.fetch(state) })
        .upcoming.includes(event_organizer: :user).order(:start_time).limit(UPCOMING).to_a
    end

    def people
      People.new(players: Player.count, new_users: User.where(created_at: 30.days.ago..).count,
                 organizers: EventOrganizer.count, admins: User.where(admin: true).count,
                 signups_per_week: buckets(User, :created_at, :week, WEEKS))
    end

    def events
      Events.new(by_state: Tournament.group(:state).count, by_format: Tournament.group(:format).count,
                 per_month: buckets(Event, :start_time, :month, MONTHS), average_players: average_players)
    end

    # Players per finished tournament, none counted for one nobody played.
    def average_players
      finished = Tournament.finished.pluck(:id)
      EventParticipant.counts(finished).values.sum.fdiv(finished.size).round(1) if finished.any?
    end

    def errors
      week = (7.days.ago..)
      Errors.new(unresolved: ErrorEvent.unresolved.distinct.count(:fingerprint),
                 last_day: ErrorEvent.where(created_at: 24.hours.ago..).count,
                 csp_week: CspReport.where(created_at: week).count,
                 rate_limited_week: AuditEvent.for_action("rate_limited").where(created_at: week).count)
    end

    def period_counts(scope, column, unit)
      scope.group(Arel.sql("date_trunc('#{unit}', #{column})")).count
        .transform_keys { |time| period_start(time.in_time_zone, unit) }
    end

    def period_start(time, unit) = time.public_send(:"beginning_of_#{unit}")
  end
end
