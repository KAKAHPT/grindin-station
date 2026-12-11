# frozen_string_literal: true

module Eurostaff
  # /eurostaff/articles: the championship's news. Written by whoever may publish news (the Final TO while that
  # switch is on, a site admin always); a draft is seen only here.
  class ArticlesController < BaseController
    before_action :require_writer
    before_action :find_article, only: %i[edit update destroy step]

    def index
      @articles = Euro::Article.order(created_at: :desc).includes(:author)
        .page(params[:page].to_i.clamp(1, 10_000)).per(30)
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

    # Publish, or take back to a draft.
    def step
      publish = params[:step] == "publish"
      publish ? @article.publish! : @article.unpublish!
      Audit.record("euro_article_#{publish ? 'published' : 'unpublished'}", subject: @article, title: @article.title)
      redirect_to eurostaff_articles_path, notice: t("eurostaff.articles.#{publish ? 'published' : 'unpublished'}")
    end

    private

    def require_writer = (not_found unless access.can?(:publish_news))

    def find_article
      @article = Euro::Article.find(params.expect(:id))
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
