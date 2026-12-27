# frozen_string_literal: true

require "application_system_test_case"
require_relative "../support/rankings_fixture"

# The rankings in the owner's design of 2026-12-27 on computers, tablets and phones, in the three languages: nothing
# past the screen, no box, the figures in one row, the tabs beside the search (over it on a phone), every line opening
# its profile, and the search still held under the top bar.
class RankingsLookTest < ApplicationSystemTestCase
  include RankingsFixture

  SIZES = [[nil, :en], [[1024, 768], :es], [[820, 1100], :pt], [[390, 844], :pt], [[360, 780], :es],
           [[320, 700], :pt]].freeze
  LOOK = <<~JS
    (() => {
      const box = (el) => el.getBoundingClientRect(), q = (s) => document.querySelector(s);
      const width = document.documentElement.clientWidth, row = box(q("tr[data-player]")), tabs = box(q(".rk-tabs"));
      const search = box(q("[data-rankings-page] [type=search]"));
      const seen = [...document.querySelectorAll(".rk > *:not(dialog), .rk > *:not(dialog) *")]
        .filter((el) => el.checkVisibility() && box(el).width > 1 && !el.closest(".filter-fold-panel, .filter-fold-shade"));
      const under = document.elementFromPoint(row.right - 6, row.top + row.height / 2);
      return {
        out: seen.filter((el) => box(el).right > width - 3 || box(el).left < 3).map((el) => el.className || el.tagName),
        figures: new Set([...document.querySelectorAll(".rk-mine > div")].map((el) => Math.round(box(el).top))).size,
        tabs: width < 640 ? tabs.bottom <= search.top : Math.abs(tabs.top + tabs.height / 2 - search.top - search.height / 2) < 4,
        opens: under.matches("tr[data-player]:first-child a"),
        plain: getComputedStyle(q(".rk-table")).backgroundColor === "rgba(0, 0, 0, 0)",
        values: seen.filter((el) => el.matches("[data-player]:first-child > td")).length
      };
    })()
  JS

  setup do
    build_rankings_world
    @ana.update!(name: "Maximiliana Vasconcelos-Albuquerque")
    sign_in_as @ana
  end

  %w[elo points teams].each do |tab|
    test "the #{tab} tab at every width" do
      SIZES.each { |size, locale| assert_look(tab, size, locale) }
    end
  end

  test "the search stays in sight on the way down" do
    use_phone_viewport(width: 390, height: 400)
    visit rankings_path
    page.execute_script("window.scrollTo(0, 500)")
    assert_selector ".phone-bar[data-stuck]"
    assert_operator page.evaluate_script("document.querySelector('[type=search]').getBoundingClientRect().top"), :<, 120
  end

  private

  def assert_look(tab, size, locale)
    use_phone_viewport(width: size[0], height: size[1]) if size
    visit rankings_path(tab: tab, locale: locale)
    assert_selector ".rk-table tbody tr"
    page.execute_script("document.querySelector('tr[data-team-row]')?.setAttribute('data-player', '')")
    expected = { "out" => [], "figures" => (tab == "teams" ? 0 : 1), "tabs" => true, "opens" => tab != "teams",
                 "plain" => true, "values" => (size && size[0] < 640 ? 3 : 6) }

    assert_equal expected, page.evaluate_script(LOOK), "#{tab}, #{size&.first || 'computer'} px, #{locale}"
  end
end
