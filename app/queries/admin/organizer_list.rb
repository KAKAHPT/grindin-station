# frozen_string_literal: true

module Admin
  # The organizers of /admin/organizers with what tells who uses the account (owner, 2026-12-26): their events, the last
  # one, the last sign-in, and what they wrote when they asked. A few queries for the whole page. show: "active" (with
  # access), "no_events" (with access, and no event of their own or organized with another), "removed".
  class OrganizerList
    SHOW = %w[active no_events removed].freeze
    # The audit keeps 12 months (Admin::TrimJob).
    SIGN_INS = %w[sign_in oauth_sign_in email_confirmed].freeze

    attr_reader :show, :name

    def initialize(show: nil, name: nil, page: nil)
      @show = show.presence_in(SHOW) || SHOW.first
      @name = name.to_s.strip
      @page = page
    end

    # A page past the last one (its only organizer was just taken off it) is the last one.
    def rows
      @rows ||= page(@page).presence || page(page(1).total_pages)
    end

    def count(show) = scope(show).count

    def events_count(organizer) = events.fetch(organizer.id, 0)

    # Events they organize, or are asked to, with another.
    def together_count(organizer) = together.fetch(organizer.id, 0)

    # Its day where it is played (EventTimes).
    def last_event(organizer) = last_events[organizer.id]&.start_time&.to_date

    def last_sign_in(organizer) = sign_ins[organizer.user_id]&.to_date

    # Their request to organize (WaitlistSignup), or nil: a few were made organizers without one, and nothing a person
    # wrote is shown once they deleted the account.
    def request(organizer)
      return if organizer.user.anonymized?

      requests[organizer.user.email_address] || requests[approved_emails[organizer.user_id]]
    end

    private

    def page(number) = scope(show).order(created_at: :desc).page(number).per(50)

    def scope(show)
      organizers = EventOrganizer.joins(:user).includes(:user)
      organizers = show == "removed" ? organizers.suspended : organizers.where(suspended_at: nil)
      if show == "no_events"
        organizers = organizers.where(users: { anonymized_at: nil }).where.missing(:events)
          .where.not(id: EventCollaboration.live.select(:event_organizer_id))
      end
      search(organizers)
    end

    def search(organizers)
      return organizers if name.empty?

      pattern = "%#{User.sanitize_sql_like(name)}%"
      users = User.arel_table
      organizers.where(users[:name].matches(pattern).or(users[:email_address].matches(pattern)))
    end

    def ids = @ids ||= rows.map(&:id)
    def user_ids = @user_ids ||= rows.map(&:user_id)

    def events = @events ||= Event.where(event_organizer_id: ids).group(:event_organizer_id).count

    def together
      @together ||= EventCollaboration.live.where(event_organizer_id: ids).group(:event_organizer_id).count
    end

    def last_events
      @last_events ||= Event.where(event_organizer_id: ids, date_tba: false).where.not(start_time: nil)
        .select("DISTINCT ON (event_organizer_id) events.*").order(:event_organizer_id, start_time: :desc)
        .index_by(&:event_organizer_id)
    end

    def sign_ins
      @sign_ins ||= AuditEvent.where(action: SIGN_INS, actor_user_id: user_ids).group(:actor_user_id)
        .maximum(:created_at)
    end

    def requests
      @requests ||= WaitlistSignup.where(email: rows.map { |row| row.user.email_address } + approved_emails.values)
        .index_by(&:email)
    end

    # The e-mail each was approved with: the request keeps it when the person changes theirs.
    def approved_emails
      @approved_emails ||= AuditEvent.where(action: "organizer_approved", subject_type: "User", subject_id: user_ids)
        .order(:created_at).to_h { |audit| [audit.subject_id, audit.data["email"]] }.compact
    end
  end
end
