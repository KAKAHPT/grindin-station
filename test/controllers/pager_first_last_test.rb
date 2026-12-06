# frozen_string_literal: true

require "test_helper"

# Owner, 2026-12-06: with many players, going back to the start of the standings took one tap on Previous per page.
# The pager (app/views/kaminari, shared by every paginated list) also jumps straight to the first and the last page.
class PagerFirstLastTest < ActionDispatch::IntegrationTest
  setup do
    @tournament = TournamentBuilder.build(players: 60, organizer: event_organizers(:standard_organizer),
                                          state: :registration_open)
  end

  test "a middle page offers First, Previous, Next and Last, each keeping the scroll" do
    get play_standings_path(@tournament.slug, page: 2)

    assert_response :success
    assert_select "nav.pagination a", 4
    assert_select "nav.pagination a[data-pager-first][data-keep-scroll][aria-label=?][href*=?]", "First page", "page=1"
    assert_select "nav.pagination a[rel=prev][data-keep-scroll][href*=?]", "page=1"
    assert_select "nav.pagination a[rel=next][data-keep-scroll][href*=?]", "page=3"
    assert_select "nav.pagination a[data-pager-last][data-keep-scroll][aria-label=?][href*=?]", "Last page", "page=3"
  end

  test "the first page has no First or Previous; the last page no Next or Last" do
    get play_standings_path(@tournament.slug, page: 1)
    assert_select "nav.pagination a[data-pager-first], nav.pagination a[rel=prev]", 0
    assert_select "nav.pagination a[data-pager-last][href*=?]", "page=3"

    get play_standings_path(@tournament.slug, page: 3)
    assert_select "nav.pagination a[data-pager-last], nav.pagination a[rel=next]", 0
    assert_select "nav.pagination a[data-pager-first][href*=?]", "page=1"
  end

  test "First and Last carry the list's other params, like Previous and Next" do
    get play_standings_path(@tournament.slug, page: 2, q: "Jogador", locale: "pt")

    assert_select "nav.pagination a[data-pager-first][aria-label=?]", "Primeira página"
    assert_select "nav.pagination a[data-pager-last][aria-label=?]", "Última página"
    %w[data-pager-first data-pager-last].each do |mark|
      href = css_select("nav.pagination a[#{mark}]").first["href"]
      assert_includes href, "q=Jogador"
      assert_includes href, "locale=pt"
    end
  end
end
