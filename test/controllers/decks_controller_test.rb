# frozen_string_literal: true

require "test_helper"

class DecksControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
  include ActiveJob::TestHelper
  include RateLimitStore

  setup do
    @previous_agent = ENV.fetch("MOXFIELD_USER_AGENT", nil)
    ENV["MOXFIELD_USER_AGENT"] = "MoxKey; test"
    @cache = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
  end

  teardown do
    ENV["MOXFIELD_USER_AGENT"] = @previous_agent
    Rails.cache = @cache
  end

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
      10.times do |n| # each one ready at once, so the cap of decks waiting never answers first
        post decks_path, params: { deck: { link: "https://moxfield.com/decks/Many#{n}" } }
        Deck.find_by!(moxfield_id: "Many#{n}").update!(state: "ready")
      end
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

  # Owner, 2026-12-09: the Moxfield queue serves an event's deck first, then a new deck, then a Refresh.
  test "a new deck of My decks waits behind decks for events, a Refresh behind both" do
    sign_in
    assert_enqueued_with(job: Moxfield::ImportJob, priority: Moxfield::ImportJob::PRIORITIES[:new_deck]) do
      post decks_path, params: { deck: { link: "https://moxfield.com/decks/Prio_page1" } }
    end
    assert_enqueued_with(job: Moxfield::ImportJob, priority: Moxfield::ImportJob::PRIORITIES[:event]) do
      post decks_path(format: :json), params: { deck: { link: "https://moxfield.com/decks/Prio_box1" } }
    end
    assert_enqueued_with(job: Moxfield::ImportJob, priority: Moxfield::ImportJob::PRIORITIES[:refresh]) do
      patch refresh_deck_path(decks(:four_c_p))
    end
    assert_operator Moxfield::ImportJob::PRIORITIES[:event], :<, Moxfield::ImportJob::PRIORITIES[:new_deck]
    assert_operator Moxfield::ImportJob::PRIORITIES[:new_deck], :<, Moxfield::ImportJob::PRIORITIES[:refresh]
  end

  test "a player with three decks waiting for Moxfield cannot add a fourth" do
    3.times { |n| users(:player_one).decks.create!(moxfield_id: "Waiting#{n}", state: "importing") }
    sign_in
    assert_no_enqueued_jobs(only: Moxfield::ImportJob) do
      post decks_path, params: { deck: { link: "https://moxfield.com/decks/Fourth1" } }
    end
    assert_equal I18n.t("decks.waiting_full", count: 3), flash[:alert]
    assert_nil Deck.find_by(moxfield_id: "Fourth1")
  end

  test "three refused refreshes in ten minutes block adds and refreshes for fifteen minutes" do
    sign_in
    deck = decks(:four_c_p)
    patch refresh_deck_path(deck)
    3.times { patch refresh_deck_path(deck) }
    assert_equal 1, AuditEvent.where(action: "moxfield_blocked").count
    blocked = Moxfield::Guard.blocked_message(Moxfield::Guard.blocked_until(users(:player_one)))
    assert_equal blocked, flash[:alert]

    assert_no_enqueued_jobs(only: Moxfield::ImportJob) do
      post decks_path, params: { deck: { link: "https://moxfield.com/decks/Blocked1" } }
    end
    assert_equal blocked, flash[:alert]
    assert_nil Deck.find_by(moxfield_id: "Blocked1")

    travel 16.minutes
    assert_enqueued_with(job: Moxfield::ImportJob) do
      post decks_path, params: { deck: { link: "https://moxfield.com/decks/Blocked1" } }
    end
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
