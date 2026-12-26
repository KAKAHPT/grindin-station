# frozen_string_literal: true

module Admin
  # What waits for a site admin's answer, for the top of the Overview (owner, 2026-12-11): one row per kind that
  # has something waiting, oldest first inside it. Never cached: an answered request must leave at once.
  # A row the admin put away with its × (owner on a phone, 2026-12-21) is left out, with its count, until something
  # newer than that × waits there (Row#newest); the requests themselves stay on their pages.
  class Waiting
    NAMES = 3
    KINDS = %i[organizers judges featured posts euro euro_articles stream_kit_requests stream_kit api_requests].freeze
    DISMISSAL_PREFIX = "admin_waiting:"

    # names: up to NAMES of who waits, oldest first; since: when the oldest one started waiting (nil if unknown);
    # newest: when the latest one started waiting or last changed, which brings a put-away row back.
    Row = Data.define(:kind, :number, :names, :since, :path, :newest)

    include Rails.application.routes.url_helpers

    def self.dismissal_key(kind) = "#{DISMISSAL_PREFIX}#{kind}"

    # user: the admin looking (their × count); nil = every row with something waiting.
    def initialize(user: nil)
      @user = user
    end

    def rows
      @rows ||=
        [organizers, judges, featured, posts, euro, euro_articles, stream_kit_requests, stream_kit,
         api_requests].compact
          .select { |row| row.number.positive? }
          .reject { |row| put_away?(row) }
    end

    def total = rows.sum(&:number)

    private

    def organizers
      scope = WaitlistSignup.pending.order(:created_at)
      row(:organizers, scope, scope.limit(NAMES).pluck(:name), admin_organizers_path)
    end

    def judges
      scope = JudgeRequest.pending.order(:created_at)
      names = User.joins(:judge_requests).merge(scope.limit(NAMES)).pluck(:name)
      row(:judges, scope, names, admin_judges_path)
    end

    # The request has no date of its own, so no "since".
    def featured
      scope = Event.featured_waiting.order(:start_time)
      Row.new(kind: :featured, number: scope.count, names: scope.limit(NAMES).pluck(:name), since: nil,
              path: admin_events_path(featured: "requested"), newest: scope.maximum(:updated_at))
    end

    def posts
      return unless Features.on?(:feed)

      scope = Post.where("reports_count > 0 OR hidden")
      Row.new(kind: :posts, number: scope.count, names: [], since: scope.minimum(:created_at), path: admin_feed_path,
              newest: [scope.maximum(:updated_at), PostReport.where(post: scope).maximum(:created_at)].compact.max)
    end

    def euro
      return unless Features.on?(:euro)

      items = ::Euro::Waiting.everything
      Row.new(kind: :euro, number: items.size, names: items.first(NAMES).filter_map(&:name).uniq,
              since: items.first&.since, path: admin_euro_root_path, newest: items.filter_map(&:since).max)
    end

    # News articles a TO sent for a site admin's approval.
    def euro_articles
      return unless Features.on?(:euro)

      scope = ::Euro::Article.waiting
      Row.new(kind: :euro_articles, number: scope.count, names: scope.limit(NAMES).pluck(:title),
              since: scope.minimum(:submitted_at), path: eurostaff_articles_path, newest: scope.maximum(:submitted_at))
    end

    # Organizers who ask for the Stream Kit.
    def stream_kit_requests
      return unless Features.on?(:stream_kit)

      asking = StreamKit::Request.waiting.includes(:user).to_a
      Row.new(kind: :stream_kit_requests, number: asking.size, names: asking.first(NAMES).map(&:name),
              since: asking.first&.stream_kit_asked_at, path: admin_stream_kits_path,
              newest: asking.last&.stream_kit_asked_at)
    end

    # Organizers who ask for a key of the API.
    def api_requests
      return unless Features.on?(:api)

      asking = ApiKeys::Request.waiting.includes(:user).to_a
      Row.new(kind: :api_requests, number: asking.size, names: asking.first(NAMES).map(&:name),
              since: asking.first&.api_asked_at, path: admin_api_keys_path, newest: asking.last&.api_asked_at)
    end

    # Problems reported from the Stream Kit's docks.
    def stream_kit
      return unless Features.on?(:stream_kit)

      scope = StreamKit::Report.open.order(:created_at)
      names = scope.limit(NAMES).includes(kit: { event_organizer: :user }).map { |report| report.kit.name }
      row(:stream_kit, scope, names.uniq, admin_stream_kits_path)
    end

    def row(kind, scope, names, path)
      Row.new(kind: kind, number: scope.count, names: names, since: scope.minimum(:created_at), path: path,
              newest: scope.maximum(:created_at))
    end

    # Put away by this admin and nothing newer since. A row that cannot say when it last changed stays away.
    def put_away?(row)
      dismissed = dismissals[self.class.dismissal_key(row.kind)]
      dismissed.present? && (row.newest.nil? || row.newest <= dismissed)
    end

    def dismissals
      @dismissals ||=
        if @user
          ActivityDismissal.where(user: @user).where("key LIKE ?", "#{DISMISSAL_PREFIX}%")
            .pluck(:key, :dismissed_at).to_h
        else
          {}
        end
    end
  end
end
