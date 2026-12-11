# frozen_string_literal: true

require "test_helper"

module Euro
  class ArticlesTest < ActionDispatch::IntegrationTest
    include EuroStaff

    teardown { Features.settings = nil }

    def article(title, state: "published", at: Time.current, body: "First paragraph.\n\nSecond <b>one</b>.")
      Article.create!(title: title, body: body, author: users(:player_one), state: state,
                      published_at: (at if state == "published"))
    end

    test "a published article has its own page: title, date, text in paragraphs, nothing run as markup" do
      news = article("Lisbon opens the season")
      get euro_article_path(news.slug)

      assert_response :success
      assert_select "article[data-euro-article] h1", text: "Lisbon opens the season"
      assert_select "[data-euro-article-body] p", count: 2
      assert_select "[data-euro-article-body] b", count: 0
      assert_includes response.body, "Second &lt;b&gt;one&lt;/b&gt;."
      assert_select "title", text: /Lisbon opens the season/
      assert_select "a[href='#{euro_path(tab: 'news')}']"
      get euro_article_path("nothing-here")
      assert_response :not_found
    end

    test "the News tab lists published articles, newest first; the overview shows the latest three" do
      article("Oldest", at: 4.days.ago)
      article("Old", at: 3.days.ago)
      article("Newer", at: 2.days.ago)
      newest = article("Newest", at: 1.day.ago)
      article("Hidden draft", state: "draft")

      get euro_path(tab: "news")
      assert_select "[data-euro-news] [data-euro-news-item]", count: 4
      assert_select "[data-euro-news] a[data-euro-news-item]:first-of-type[href='#{euro_article_path(newest.slug)}']"
      assert_select "[data-euro-news]", text: /Hidden draft/, count: 0

      get euro_path
      assert_select "[data-euro-latest-news] [data-euro-news-item]", count: 3
      assert_select "[data-euro-latest-news]", text: /Oldest/, count: 0
    end

    test "without news the tab says so and the overview shows no news box" do
      get euro_path(tab: "news")
      assert_select "[data-euro-soon]"
      get euro_path
      assert_select "[data-euro-latest-news]", count: 0
    end

    test "the sitemap lists published articles only, and nothing of them with the module off" do
      news = article("Lisbon opens the season")
      draft = article("Not yet", state: "draft")
      get "/sitemap.xml"
      assert_includes response.body, euro_article_url(news.slug)
      assert_not_includes response.body, draft.slug

      Features.settings = Features.launch
      get "/sitemap.xml"
      assert_not_includes response.body, news.slug
      get "/euro/news/#{news.slug}"
      assert_response :not_found
    end

    test "the article and the news list render in the three languages" do
      news = article("Lisbon opens the season")
      %w[en pt es].each do |locale|
        get euro_article_path(news.slug, locale: locale)
        assert_response :success
        get euro_path(tab: "news", locale: locale)
        assert_response :success
      end
    end
  end
end
