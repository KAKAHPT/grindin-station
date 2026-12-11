# frozen_string_literal: true

require "test_helper"

module Eurostaff
  class ArticlesControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
    include EuroStaff

    teardown { Features.settings = nil }

    setup do
      @final = euro_final_to(users(:player_one))
      @spain = euro_country_to(users(:player_two), country: "ES")
    end

    def write(title: "Lisbon opens the season", body: "First paragraph.\n\nSecond paragraph.", **more)
      post eurostaff_articles_path, params: { article: { title: title, body: body, **more } }
    end

    test "the Final TO writes a draft, which the public never sees, then publishes it" do
      euro_sign_in users(:player_one)
      get eurostaff_articles_path
      assert_select "[data-euro-no-articles]"

      assert_difference -> { Euro::Article.count }, 1 do
        write
      end
      article = Euro::Article.sole
      assert_redirected_to edit_eurostaff_article_path(article)
      assert_equal %w[draft lisbon-opens-the-season], [article.state, article.slug]
      assert_equal users(:player_one), article.author
      assert_nil article.published_at
      get euro_article_path(article.slug)
      assert_response :not_found

      patch eurostaff_article_step_path(article, step: "publish")
      assert_redirected_to eurostaff_articles_path
      assert article.reload.published?
      assert_not_nil article.published_at
      assert_equal 1, AuditEvent.where(action: "euro_article_published").count
      get eurostaff_articles_path
      assert_select "tr[data-euro-article='#{article.id}']", text: /Published/

      patch eurostaff_article_step_path(article, step: "unpublish")
      assert article.reload.draft?
      get euro_article_path(article.slug)
      assert_response :not_found
    end

    test "an article is changed and deleted; its address stays the same once written" do
      euro_sign_in users(:player_one)
      write
      article = Euro::Article.sole
      patch eurostaff_article_path(article), params: { article: { title: "A new title", body: "Other text." } }
      assert_redirected_to edit_eurostaff_article_path(article)
      assert_equal ["A new title", "Other text.", "lisbon-opens-the-season"],
                   article.reload.values_at(:title, :body, :slug)

      assert_difference -> { Euro::Article.count }, -1 do
        delete eurostaff_article_path(article)
      end
      assert_equal 1, AuditEvent.where(action: "euro_article_deleted").count
    end

    test "a title or text missing or too long is refused with the reason, and two articles never share an address" do
      euro_sign_in users(:player_one)
      assert_no_difference -> { Euro::Article.count } do
        write(title: " ")
        assert_response :unprocessable_content
        assert_select "[data-article-errors]"
        write(body: "")
        write(title: "x" * 121)
        write(body: "x" * 20_001)
      end
      write
      write
      write(title: "!!!")
      slugs = Euro::Article.order(:created_at).pluck(:slug)
      assert_equal %w[lisbon-opens-the-season lisbon-opens-the-season-2], slugs.first(2)
      assert_match(/\Anews(-\d+)?\z/, slugs.last)
    end

    test "only a real picture becomes the cover" do
      euro_sign_in users(:player_one)
      write(cover: fixture_file_upload("cover1.jpg", "image/jpeg"))
      assert Euro::Article.sole.cover.attached?
      assert_no_difference -> { Euro::Article.count } do
        write(title: "Other", cover: fixture_file_upload("not-an-image.txt", "text/plain"))
      end
      write(title: "Third", cover: "not-a-file.png")
      assert_not Euro::Article.find_by!(title: "Third").cover.attached?
    end

    test "country and regional TOs have no Articles; with the switch off only a site admin writes" do
      euro_sign_in users(:player_two)
      get eurostaff_root_path
      assert_select "[data-eurostaff] a[href='#{eurostaff_articles_path}']", count: 0
      get eurostaff_articles_path
      assert_response :not_found
      assert_no_difference -> { Euro::Article.count } do
        write
      end
      assert_response :not_found

      Euro::Permissions.set!(:final_to_publishes_news, false)
      euro_sign_in users(:player_one)
      get eurostaff_articles_path
      assert_response :not_found
      euro_sign_in users(:admin_user)
      write
      assert_equal 1, Euro::Article.count
    end

    test "the pages render in the three languages" do
      euro_sign_in users(:player_one)
      write
      %w[en pt es].each do |locale|
        get eurostaff_articles_path(locale: locale)
        assert_response :success
        get edit_eurostaff_article_path(Euro::Article.sole, locale: locale)
        assert_response :success
        get new_eurostaff_article_path(locale: locale)
        assert_response :success
      end
    end
  end
end
