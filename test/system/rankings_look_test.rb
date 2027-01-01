# frozen_string_literal: true

require "application_system_test_case"
require_relative "../support/rankings_fixture"

# The rankings on computers, tablets and phones, in the three languages: nothing past the screen nor on top of another
# text, everything on the site's left edge, the figures at the right of the title (none on a phone), the viewer's own
# line over the list and in its columns, the tabs beside the search (on a phone over it and across the screen), every
# line opening its profile, and the search still held under the top bar.
class RankingsLookTest < ApplicationSystemTestCase
  include RankingsFixture

  SIZES = [[nil, :en], [[1024, 768], :es], [[820, 1100], :pt], [[640, 900], :es], [[390, 844], :pt], [[360, 780], :es],
           [[320, 700], :pt]].freeze
  LOOK = <<~JS
    (() => {
      const box = (el) => el.getBoundingClientRect(), q = (s) => document.querySelector(s);
      const width = document.documentElement.clientWidth, row = box(q("tr[data-player]")), tabs = box(q(".rk-tabs"));
      const search = box(q("[data-rankings-page] [type=search]")), head = box(q(".rk h1")), me = q(".rk-line");
      const figures = q(".rk-figures"), id = box(q(".rk-id")), columns = (line) => [".rk-pos", ".rk-who", ".rk-val"].map((cell) => box(line.querySelector(cell)));
      const seen = [...document.querySelectorAll(".rk > *:not(dialog), .rk > *:not(dialog) *")]
        .filter((el) => el.checkVisibility() && box(el).width > 1 && !el.closest(".filter-fold-panel, .filter-fold-shade"));
      const words = seen.filter((el) => [...el.childNodes].some((node) => node.nodeType === 3 && node.data.trim()))
        .map((el) => { const range = document.createRange(); range.selectNodeContents(el); return [...range.getClientRects()].map((line) => [el, line]) }).flat();
      const over = words.filter(([a, one], i) => words.slice(i + 1).some(([b, two]) => !a.contains(b) && !b.contains(a) &&
        one.left < two.right - 1 && two.left < one.right - 1 && one.top < two.bottom - 3 && two.top < one.bottom - 3));
      const under = document.elementFromPoint(row.right - 6, row.top + row.height / 2);
      return {
        out: seen.filter((el) => box(el).right > width - 3 || box(el).left < 3).map((el) => el.className || el.tagName),
        over: over.map(([el]) => el.textContent.trim()),
        edge: Math.round(head.left - (width >= 768 ? Math.max(24, (width - 1120) / 2) : 16)),
        me: !me ? null : columns(me).every((cell, i) => {
          const other = columns(q("tr.rk-own"))[i];
          return Math.abs(cell.left - other.left) < 2 || Math.abs(cell.right - other.right) < 2;
        }) && box(me).bottom <= row.top,
        figures: !figures.checkVisibility() ? "none" : box(figures).left >= id.right ? "beside" : "under",
        tabs: width < 640 ? tabs.bottom <= search.top && Math.abs(tabs.width - (width - 32)) < 2 : Math.abs(tabs.top + tabs.height / 2 - search.top - search.height / 2) < 4,
        opens: under.matches("tr[data-player]:first-child a"),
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
    assert_selector ".rk-list tbody tr"
    page.execute_script("document.querySelector('tr[data-team-row]')?.setAttribute('data-player', '')")
    expected = { "out" => [], "over" => [], "edge" => 0, "me" => true, "tabs" => true, "opens" => tab != "teams",
                 "figures" => figures_place(size&.first), "values" => 3 }

    assert_equal expected, page.evaluate_script(LOOK), "#{tab}, #{size&.first || 'computer'} px, #{locale}"
  end

  # Between a phone and a small tablet there is no room beside the title.
  def figures_place(width) = width.nil? || width >= 820 ? "beside" : { true => "none", false => "under" }[width < 640]
end
