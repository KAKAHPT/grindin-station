# frozen_string_literal: true

module Euro
  module Articles
    # One step of a news article (owner, 2026-12-11): the author sends it for approval (every site admin is told),
    # a site admin publishes or sends it back (its author is told), or it is taken down. Audited. The controller
    # has already checked who may take which step.
    class Step
      AUDITS = { "publish" => "euro_article_published", "unpublish" => "euro_article_unpublished",
                 "send" => "euro_article_submitted", "send_back" => "euro_article_sent_back" }.freeze

      def self.call(article, step, by:) = new(article, by).call(step)

      def initialize(article, user)
        @article = article
        @user = user
      end

      def call(step)
        was_pending = @article.pending?
        change(step)
        Audit.record(AUDITS.fetch(step), actor: @user, subject: @article, title: @article.title)
        tell(step, was_pending)
      end

      private

      def change(step)
        case step
        when "publish" then @article.publish!
        when "unpublish" then @article.unpublish!
        when "send" then @article.submit!
        when "send_back" then @article.update!(state: "draft")
        end
      end

      def tell(step, was_pending)
        case step
        when "send" then ::Notify.create_for(User.where(admin: true).ids, kind: "euro_article_waiting",
                                                                          subject: @article)
        when "send_back" then tell_author("euro_article_sent_back")
        when "publish" then tell_author("euro_article_approved") if was_pending
        end
      end

      def tell_author(kind)
        return if @article.author_id.nil? || @article.author_id == @user.id

        ::Notify.create_for([@article.author_id], kind: kind, subject: @article)
      end
    end
  end
end
