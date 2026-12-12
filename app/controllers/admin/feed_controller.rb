# frozen_string_literal: true

module Admin
  # /admin/feed: reported or hidden posts; Keep clears the reports and shows the post again, Remove deletes it.
  class FeedController < BaseController
    def index
      @posts = Post.where("reports_count > 0 OR hidden").order(reports_count: :desc, created_at: :desc)
        .preload(:event, :user).page(params[:page]).per(50)
      @paused = Posts::Feed.paused?
      @posting = Posts::Feed.posting?
      @running = Tournament.where(state: %i[swiss single_elimination]).count
    end

    # The emergency brake: pause the whole social feed (reads and posts), or resume it.
    def pause
      Posts::Feed.paused? ? Posts::Feed.resume! : Posts::Feed.pause!
      Audit.record("feed_paused", featured: Posts::Feed.paused?)
      redirect_to admin_feed_path,
                  notice: t(Posts::Feed.paused? ? "admin.feed.paused_notice" : "admin.feed.resumed_notice")
    end

    # Whether anyone may write on the feed; off by default (owner, 2026-12-12).
    def posting
      Posts::Feed.posting? ? Posts::Feed.stop_posting! : Posts::Feed.allow_posting!
      Audit.record("feed_posting_switched", on: Posts::Feed.posting?)
      redirect_to admin_feed_path,
                  notice: t(Posts::Feed.posting? ? "admin.feed.posting_on_notice" : "admin.feed.posting_off_notice")
    end

    def keep
      post = Post.find(params.expect(:id))
      Post.transaction do
        post.post_reports.delete_all
        post.update_columns(hidden: false, reports_count: 0) # rubocop:disable Rails/SkipsModelValidations -- counter column
      end
      Audit.record("post_kept", subject: post.user, event: post.event, post_id: post.id)
      redirect_to admin_feed_path, notice: t("admin.feed.kept")
    end

    def remove
      post = Post.find(params.expect(:id))
      post.destroy!
      Audit.record("post_removed", subject: post.user, event: post.event, post_id: post.id, by: current_user.id)
      redirect_to admin_feed_path, notice: t("admin.feed.removed")
    end
  end
end
