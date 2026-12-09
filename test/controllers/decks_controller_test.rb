# frozen_string_literal: true

require "test_helper"

class DecksControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
  include ActiveJob::TestHelper
  include RateLimitStore

  setup do
    @previous_agent = ENV.fetch("MOXFIELD_USER_AGENT", nil)
    ENV["MOXFIELD_USER_AGENT"] = "MoxKey; test"
  end

  teardown { ENV["MOXFIELD_USER_AGENT"] = @previous_agent }

  def sign_in(user = users(:player_one))
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end

  test "signed out goes to sign in" do
    get decks_path
    assert_redirected_to new_session_path
  end

  test "index lists only the viewer's decks" do
    users(:player_two).decks.create!(moxfield_id: "OtherDeck1", name: "Not mine", state: "ready")
    sign_in
    get decks_path
    assert_response :success
    assert_select "[data-deck]", 1
    assert_select "[data-deck] h3", text: "4CP"
    assert_select "[data-deck] img[alt=W]"
    assert_no_match "Not mine", response.body
  end

  test "create with a Moxfield link adds an importing deck and enqueues" do
    sign_in
    assert_enqueued_with(job: Moxfield::ImportJob) do
      post decks_path, params: { deck: { link: "https://moxfield.com/decks/Brand_new-1" } }
    end
    assert_redirected_to decks_path
    assert_equal "importing", users(:player_one).decks.find_by(moxfield_id: "Brand_new-1").state
  end

  test "create with another site's link shows the only Moxfield error" do
    sign_in
    assert_no_difference("Deck.count") { post decks_path, params: { deck: { link: "https://archidekt.com/decks/1" } } }
    assert_redirected_to decks_path
    assert_equal I18n.t("decks.only_moxfield"), flash[:alert]
  end

  test "an eleventh import in a minute is refused" do
    sign_in
    with_memory_rate_limit_store do
      10.times { |n| post decks_path, params: { deck: { link: "https://moxfield.com/decks/Many#{n}" } } }
      post decks_path, params: { deck: { link: "https://moxfield.com/decks/Many10" } }
    end
    assert_redirected_to decks_path
    assert_equal I18n.t("decks.too_many"), flash[:alert]
    assert_nil Deck.find_by(moxfield_id: "Many10")
  end

  test "refresh within a minute is refused with the time left" do
    sign_in
    deck = decks(:four_c_p)
    patch refresh_deck_path(deck)
    assert_equal "importing", deck.reload.state
    patch refresh_deck_path(deck)
    assert_match(/\d+/, flash[:alert])
  end

  test "destroy removes only the viewer's deck" do
    other = users(:player_two).decks.create!(moxfield_id: "OtherDeck2", state: "ready")
    sign_in
    delete deck_path(other)
    assert_response :not_found
    assert Deck.exists?(other.id)
    delete deck_path(decks(:four_c_p))
    assert_redirected_to decks_path
    assert_not Deck.exists?(decks(:four_c_p).id)
  end

  test "a failed unreadable deck shows the message and Try again" do
    decks(:four_c_p).update!(state: "failed", failure: "unreadable")
    sign_in
    get decks_path
    assert_select "[data-deck-failure]", text: I18n.t("decks.failure.unreadable")
    assert_select "[data-deck] form[action=?]", refresh_deck_path(decks(:four_c_p))
  end

  test "with the import off the add box says so and adds nothing" do
    ENV["MOXFIELD_USER_AGENT"] = nil
    sign_in
    get decks_path
    assert_select "[data-decks-off]"
    assert_no_difference("Deck.count") { post decks_path, params: { deck: { link: "https://moxfield.com/decks/Off1" } } }
  end

  test "preview draws the deck inside the asking frame, counts by type and the green date" do
    sign_in
    get preview_deck_path(decks(:four_c_p)), headers: { "Turbo-Frame" => "deck_preview_x" }
    assert_response :success
    assert_select "turbo-frame#deck_preview_x [data-deck-preview=ready]"
    assert_select "[data-deck-counts]", text: /Creatures 1 · Instants 1 · Lands 1/
    assert_select "[data-deck-updated=fresh]"
  end

  test "another player's deck has no preview" do
    other = users(:player_two).decks.create!(moxfield_id: "OtherDeck3", state: "ready")
    sign_in
    get preview_deck_path(other)
    assert_response :not_found
  end

  test "Import from a registration box answers with the deck to pick" do
    sign_in
    post decks_path, params: { deck: { link: "https://moxfield.com/decks/FromBox1" } }, as: :json
    assert_response :success
    body = response.parsed_body
    assert_equal "importing", body["state"]
    assert_equal users(:player_one).decks.find_by(moxfield_id: "FromBox1").id, body["id"]
    post decks_path, params: { deck: { link: "https://example.com/x" } }, as: :json
    assert_response :unprocessable_content
    assert_equal I18n.t("decks.only_moxfield"), response.parsed_body["error"]
  end

  test "the user menu links to My decks" do
    sign_in
    get decks_path
    assert_select ".topbar-me-card a[href=?]", decks_path
  end
end
