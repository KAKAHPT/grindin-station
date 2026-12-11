# frozen_string_literal: true

module Eurostaff
  # /eurostaff/articles: the championship's news. Written by the Country Host TO and the country TOs while their
  # switches are on, and by site admins (owner, 2026-12-11). A TO sees and changes only their own articles and sends
  # them for approval; a site admin sees them all, publishes, sends back, takes down. A draft is seen only here.
  class ArticlesController < BaseController
    # Who takes which step, and from which state: the site admin (:approver), whoever publishes without approval
    # (:publisher: a site admin, or the Country Host TO on their own), a country TO (:asker), or anyone (:any).
    STEPS = { "publish" => [:publisher, %w[draft pending]], "send_back" => [:approver, %w[pending]],
              "send" => [:asker, %w[draft]], "unpublish" => [:any, %w[published]] }.freeze

    before_action :require_writer
    before_action :find_article, only: %i[edit update destroy step]
    before_action :require_changeable, only: %i[update destroy]

    def index
      @articles = articles.order(created_at: :desc).includes(:author)
        .page(params[:page].to_i.clamp(1, 10_000)).per(30)
      @articles_waiting = Euro::Article.pending.count if publisher?
    end

    def new
      @article = Euro::Article.new
    end

    def edit; end

    def create
      @article = Euro::Article.new(answers.merge(author: Current.user))
      return render :new, status: :unprocessable_content unless save

      redirect_to edit_eurostaff_article_path(@article), notice: t("eurostaff.articles.saved")
    end

    def update
      @article.assign_attributes(answers)
      return render :edit, status: :unprocessable_content unless save

      redirect_to edit_eurostaff_article_path(@article), notice: t("eurostaff.articles.saved")
    end

    def destroy
      @article.destroy!
      Audit.record("euro_article_deleted", title: @article.title, slug: @article.slug)
      redirect_to eurostaff_articles_path, notice: t("eurostaff.articles.deleted")
    end

    # publish / send_back (a site admin), send (the author's draft), unpublish (a site admin, or the author's own).
    def step
      step = params[:step]
      return redirect_to(eurostaff_articles_path, alert: t("eurostaff.articles.not_now")) unless step_allowed?(step)

      Euro::Articles::Step.call(@article, step, by: Current.user)
      redirect_to eurostaff_articles_path, notice: t("eurostaff.articles.steps.#{step}")
    end

    private

    def require_writer = (not_found unless access.can?(:write_news))
    def publisher? = access.can?(:publish_news)
    def own_publisher? = access.can?(:publish_own_news)
    def articles = publisher? ? Euro::Article.all : Euro::Article.where(author: Current.user)

    def find_article
      @article = articles.find(params.expect(:id))
    end

    # A TO changes their article only while it is a draft; once sent or published, a site admin decides.
    def require_changeable
      return if own_publisher? || @article.draft?

      redirect_to eurostaff_articles_path, alert: t("eurostaff.articles.locked")
    end

    def step_allowed?(step)
      who, states = STEPS[step]
      return false unless states&.include?(@article.state)

      case who
      when :publisher then own_publisher?
      when :approver then publisher?
      when :asker then !own_publisher?
      else true
      end
    end

    # Texts trimmed; only a real upload ever becomes the cover, and a field sent empty keeps the one there.
    def answers
      sent = params.expect(article: %i[title body cover])
      texts = sent.slice(:title, :body).to_h.transform_values { |text| text.to_s.strip }
      sent[:cover].is_a?(ActionDispatch::Http::UploadedFile) ? texts.merge(cover: sent[:cover]) : texts
    end

    def save = Prosopite.pause { @article.save }
  end
end
