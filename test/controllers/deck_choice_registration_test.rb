# frozen_string_literal: true

require "test_helper"

# Registering with a deck from My decks (Moxfield decks, 2026-12-09): the registration keeps a frozen copy.
class DeckChoiceRegistrationTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
  include ActiveJob::TestHelper

  setup do
    @previous_agent = ENV.fetch("MOXFIELD_USER_AGENT", nil)
    ENV["MOXFIELD_USER_AGENT"] = "MoxKey; test"
    @event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                     state: :registration_open)
    @user = User.create!(name: "Deck Player", email_address: "deck-#{SecureRandom.hex(4)}@example.com",
                         password: "password123", confirmed_at: Time.current)
    @deck = @user.decks.create!(moxfield_id: "jrEYWVwmNkmcu1ykoAIHBg", name: "4CP", state: "ready",
                                data: decks(:four_c_p).data, imported_at: 2.days.ago)
  end

  teardown { ENV["MOXFIELD_USER_AGENT"] = @previous_agent }

  def sign_in(user = @user)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end

  def register(entry)
    post tournament_event_participants_path(@event), params: { event_participant: { accepted_terms: "1", **entry } }
  end

  def entry = @event.event_participants.find_by(player: @user.player)

  test "registering with a ready deck freezes its copy" do
    sign_in
    register(deck_id: @deck.id)
    assert_redirected_to tournament_path(@event)
    assert_equal "4CP", entry.deck_snapshot["name"]
    assert_equal @deck.id, entry.deck_id
    assert_equal "https://moxfield.com/decks/jrEYWVwmNkmcu1ykoAIHBg", entry.decklist
    assert_equal "Kraum, Ludevic's Opus / Tymna the Weaver", entry.commander
  end

  test "registering with someone else's deck is refused" do
    other = users(:player_one).decks.create!(moxfield_id: "NotMine1", state: "ready", data: @deck.data)
    sign_in
    register(deck_id: other.id)
    assert_nil entry
    assert_equal I18n.t("decks.choice.not_yours"), flash[:alert]
  end

  test "registering with a deck still importing is refused" do
    @deck.update!(state: "importing")
    sign_in
    register(deck_id: @deck.id)
    assert_nil entry
    assert_equal I18n.t("decks.choice.not_ready"), flash[:alert]
  end

  test "an unreadable deck is refused with the message" do
    @deck.update!(state: "failed", failure: "unreadable")
    sign_in
    register(decklist: "https://moxfield.com/decks/jrEYWVwmNkmcu1ykoAIHBg")
    assert_nil entry
    assert_equal I18n.t("decks.failure.unreadable"), flash[:alert]
  end

  test "a new pasted link starts the import and asks to confirm when ready" do
    sign_in
    assert_enqueued_with(job: Moxfield::ImportJob) { register(decklist: "https://moxfield.com/decks/Fresh123") }
    assert_nil entry
    assert_equal I18n.t("decks.choice.importing"), flash[:alert]
    assert_equal "importing", @user.decks.find_by(moxfield_id: "Fresh123").state
  end

  test "a pasted link of Moxfield down still registers with the link" do
    @deck.update!(state: "failed", failure: "unavailable")
    sign_in
    register(decklist: "https://moxfield.com/decks/jrEYWVwmNkmcu1ykoAIHBg")
    assert_equal "https://moxfield.com/decks/jrEYWVwmNkmcu1ykoAIHBg", entry.decklist
    assert_nil entry.deck_snapshot
  end

  test "with import off the link field works as before" do
    ENV["MOXFIELD_USER_AGENT"] = nil
    sign_in
    get play_event_path(@event.slug)
    assert_select "[data-registration] select[name='event_participant[deck_id]']", count: 0
    register(decklist: "https://moxfield.com/decks/Whatever9")
    assert_equal "https://moxfield.com/decks/Whatever9", entry.decklist
    # The link field is on the You card, once registered (2026-12-10).
    get play_event_path(@event.slug)
    assert_select "[data-you] input[name='event_participant[decklist]']"
  end

  # The deck box is on the You card once registered, never in the registration box (2026-12-10).
  test "the You card offers My decks, who sees the list and Refresh then Save" do
    sign_in
    get play_event_path(@event.slug)
    assert_select "[data-registration] select[name='event_participant[deck_id]']", count: 0
    register({})
    get play_event_path(@event.slug)
    assert_select "[data-you] select[name='event_participant[deck_id]'] option[value=?]", @deck.id
    assert_select "[data-you] [data-deck-note]", text: I18n.t("decks.note.public")
    assert_select "[data-you] [data-deck-confirm]", text: I18n.t("decks.confirm")
    @user.update!(share_decklists: false)
    get play_event_path(@event.slug)
    shown = I18n.t("decks.note.private_html", account: I18n.t("decks.note.account"))
    assert_select "[data-you] [data-deck-note]", text: shown
    assert_select "[data-you] [data-deck-note] a[href=?]", account_path(section: "visibility")
  end

  test "a registered player changes the deck and the copy follows" do
    sign_in
    register(deck_id: @deck.id)
    kinnan = @user.decks.create!(moxfield_id: "Kinnan1", name: "Kinnan", state: "ready",
                                 data: @deck.data.merge("name" => "Kinnan", "url" => "https://moxfield.com/decks/Kinnan1"))
    patch tournament_event_participant_path(@event, entry), params: { event_participant: { deck_id: kinnan.id } }
    assert_equal "Kinnan", entry.deck_snapshot["name"]
    assert_equal "https://moxfield.com/decks/Kinnan1", entry.decklist
  end

  test "saving again without a change keeps the copy, even after the deck left My decks" do
    sign_in
    register(deck_id: @deck.id)
    @deck.destroy!
    patch tournament_event_participant_path(@event, entry),
          params: { event_participant: { decklist: "https://moxfield.com/decks/jrEYWVwmNkmcu1ykoAIHBg" } }
    assert_equal "4CP", entry.deck_snapshot["name"]
    assert_nil flash[:alert]
  end

  test "a league sign-up uses the same choice" do
    league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                 state: :registration_open)
    sign_in
    post league_registration_path(league), params: { accepted_terms: "1", event_participant: { deck_id: @deck.id } }
    participant = league.event_participants.find_by!(player: @user.player)
    assert_equal "4CP", participant.deck_snapshot["name"]
  end
  test "a new link typed while the select keeps the registered deck uses the new link" do
    sign_in
    register(deck_id: @deck.id)
    other = @user.decks.create!(moxfield_id: "Other999", name: "Other", state: "ready",
                                data: @deck.data.merge("name" => "Other", "url" => "https://moxfield.com/decks/Other999"))
    patch tournament_event_participant_path(@event, entry),
          params: { event_participant: { deck_id: @deck.id, decklist: "https://moxfield.com/decks/Other999" } }
    assert_equal "Other", entry.deck_snapshot["name"]
    assert_equal other.id, entry.deck_id
  end

  test "picking another deck while the old link is still in the box uses the picked deck" do
    sign_in
    register(deck_id: @deck.id)
    other = @user.decks.create!(moxfield_id: "Other999", name: "Other", state: "ready",
                                data: @deck.data.merge("name" => "Other", "url" => "https://moxfield.com/decks/Other999"))
    patch tournament_event_participant_path(@event, entry),
          params: { event_participant: { deck_id: other.id, decklist: @deck.data["url"] } }
    assert_equal "Other", entry.deck_snapshot["name"]
  end

  test "a new link while three decks wait for Moxfield is refused" do
    Deck::MAX_WAITING.times { |n| @user.decks.create!(moxfield_id: "Busy#{n}", state: "importing") }
    sign_in
    assert_no_enqueued_jobs(only: Moxfield::ImportJob) { register(decklist: "https://moxfield.com/decks/OneMore1") }
    assert_equal I18n.t("decks.waiting_full", count: 3), flash[:alert]
    assert_nil entry
  end

  test "a deck pasted at registration goes first in the Moxfield queue" do
    sign_in
    assert_enqueued_with(job: Moxfield::ImportJob, priority: Moxfield::ImportJob::PRIORITIES[:event]) do
      register(decklist: "https://moxfield.com/decks/Fresh999")
    end
  end

  test "while Moxfield is down a new link registers without a copy" do
    Moxfield.mark_down!
    sign_in
    register(decklist: "https://moxfield.com/decks/Fresh123")
    assert_equal "https://moxfield.com/decks/Fresh123", entry.decklist
    assert_nil entry.deck_snapshot
    assert @user.decks.exists?(moxfield_id: "Fresh123")
  end
end
