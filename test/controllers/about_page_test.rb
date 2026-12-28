# frozen_string_literal: true

require "test_helper"

# /about: where Grindin Station started and what was built, in the three languages, linked from the footer.
class AboutPageTest < ActionDispatch::IntegrationTest
  CANIVETE = "https://github.com/fbatista/canivete"

  test "the page credits Canivete and its author, and links to it once" do
    { en: "About Grindin Station", pt: "Sobre o Grindin Station", es: "Sobre Grindin Station" }.each do |locale, title|
      get about_path(locale: locale)

      assert_response :success
      assert_select "h1", text: title
      assert_select "[data-about] dl > div", 2
      assert_select "[data-about] a", 1
      assert_select "[data-about] a[href=?][target=_blank][rel=noopener]", CANIVETE, text: "Canivete"
      assert_select "[data-about] dd", text: /Fábio Batista/
      assert_select "[data-about]", text: /cEDH PT/, count: 0
    end
  end

  test "the footer leads to it, and so does the sitemap" do
    get root_path(locale: :pt)
    assert_select "footer a[data-about-link][href=?]", about_path(locale: :pt), text: "Sobre"

    get sitemap_path
    assert_includes response.body, about_url
  end
end
