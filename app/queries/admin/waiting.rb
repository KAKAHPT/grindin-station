# frozen_string_literal: true

module Admin
  # What waits for a site admin's answer, for the top of the Overview (owner, 2026-12-11): one row per kind that
  # has something waiting, oldest first inside it. Never cached: an answered request must leave at once.
  class Waiting
    NAMES = 3

    # names: up to NAMES of who waits, oldest first; since: when the oldest one started waiting (nil if unknown).
    Row = Data.define(:kind, :number, :names, :since, :path)

    include Rails.application.routes.url_helpers

    def rows
      @rows ||= [organizers, judges, featured, posts, euro, euro_articles].compact.select { |row| row.number.positive? }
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
              path: admin_events_path(featured: "requested"))
    end

    def posts
      return unless Features.on?(:feed)

      scope = Post.where("reports_count > 0 OR hidden")
      Row.new(kind: :posts, number: scope.count, names: [], since: scope.minimum(:created_at), path: admin_feed_path)
    end

    def euro
      return unless Features.on?(:euro)

      items = ::Euro::Waiting.everything
      Row.new(kind: :euro, number: items.size, names: items.first(NAMES).filter_map(&:name).uniq,
              since: items.first&.since, path: admin_euro_root_path)
    end

    # News articles a TO sent for a site admin's approval.
    def euro_articles
      return unless Features.on?(:euro)

      scope = ::Euro::Article.waiting
      Row.new(kind: :euro_articles, number: scope.count, names: scope.limit(NAMES).pluck(:title),
              since: scope.minimum(:submitted_at), path: eurostaff_articles_path)
    end

    def row(kind, scope, names, path)
      Row.new(kind: kind, number: scope.count, names: names, since: scope.minimum(:created_at), path: path)
    end
  end
end
