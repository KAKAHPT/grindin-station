# frozen_string_literal: true

require "test_helper"

# An event's own address (owner, 2026-12-21): a league opens at /leagues/<its link>, a tournament at /t/<its link>;
# the organizer may change it on the event's form, and every older address (and a league's code) still opens it.
class EventLinksTest < ActionDispatch::IntegrationTest
  setup do
    @league = leagues(:standard_league)
    @tournament = events(:medium_tournament)
  end

  test "a league opens at its link, and the site links to it there" do
    get league_path(@league.slug)

    assert_response :success
    assert_select "link[rel=canonical][href=?]", "http://www.example.com/leagues/#{@league.slug}"
    get leagues_path
    assert_select "a[href=?]", "/leagues/#{@league.slug}"
  end

  test "a league's old address by its code still opens it, naming the link as its own" do
    get "/leagues/#{@league.id}"

    assert_response :success
    assert_select "link[rel=canonical][href=?]", "http://www.example.com/leagues/#{@league.slug}"
  end

  test "a league's older link leads to the new one, the page's choices kept" do
    @league.update!(slug: "sal-league")

    get "/leagues/standard-league?tab=standings"

    assert_redirected_to "/leagues/sal-league?tab=standings"
    assert_response :moved_permanently
  end

  test "an unknown league link is not found" do
    get "/leagues/nothing-here"

    assert_response :not_found
  end

  test "a tournament's older link leads to the new one, on every page of it" do
    @tournament.update!(slug: "medium-open")

    get "/t/medium-tournament"
    assert_redirected_to "/t/medium-open"
    get "/t/medium-tournament/standings?q=ana"
    assert_redirected_to "/t/medium-open/standings?q=ana"
    get "/t/medium-open"
    assert_response :success
  end

  test "the organizer changes a league's link on its form" do
    sign_in users(:organizer_user)
    get edit_organizer_league_path(@league)
    assert_select "input[name='league[slug]'][value=?]", @league.slug

    patch organizer_league_path(@league), params: { league: { slug: "SAL League 2027" } }

    assert_equal "sal-league-2027", @league.reload.slug
    assert_equal @league, League.at_link("standard-league")
  end

  test "a link taken by another event is refused on the form" do
    sign_in users(:organizer_user)

    patch organizer_league_path(@league), params: { league: { slug: @tournament.slug } }

    assert_response :unprocessable_content
    assert_equal "standard-league", @league.reload.slug
  end

  test "the organizer changes a tournament's link on its form" do
    sign_in users(:organizer_user)
    get edit_organizer_tournament_path(@tournament)
    assert_select "input[name='tournament[slug]'][value=?]", @tournament.slug

    patch organizer_tournament_path(@tournament), params: { tournament: { slug: "medium-open" } }

    assert_equal "medium-open", @tournament.reload.slug
  end

  test "the stream feeds still answer at a tournament's older link" do
    @tournament.update!(slug: "medium-open")

    get "/api/v1/events/medium-tournament/info"

    assert_response :success
  end

  test "the form's live preview ignores a link typed or emptied there" do
    sign_in users(:organizer_user)

    get preview_organizer_tournament_path(@tournament), params: { tournament: { slug: "" } }
    assert_response :success
    get preview_organizer_tournaments_path, params: { tournament: { name: "Open", slug: "Bad Link!" } }
    assert_response :success
  end

  private

  def sign_in(user)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end
end
