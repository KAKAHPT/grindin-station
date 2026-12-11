# frozen_string_literal: true

require "application_system_test_case"

# Owner on staging, 2026-12-11: on a phone the deck box's two fields (the My decks list and the pasted link) wrote
# their text at the 16 px of every phone field, far larger than the rest of the box, and cut the commanders' names.
class DeckBoxPhoneFieldsTest < ApplicationSystemTestCase
  setup do
    @previous_agent = ENV.fetch("MOXFIELD_USER_AGENT", nil)
    ENV["MOXFIELD_USER_AGENT"] = "MoxKey; test"
    @event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                     state: :registration_open)
    @user = User.create!(name: "Deck Player", email_address: "deck-#{SecureRandom.hex(4)}@example.com",
                         password: "password123", confirmed_at: Time.current)
    deck = @user.decks.create!(moxfield_id: "jrEYWVwmNkmcu1ykoAIHBg", name: "4CP", state: "ready",
                               data: decks(:four_c_p).data, imported_at: 1.hour.ago)
    Registrations::Enroll.call(event: @event, player: @user.player)
    @event.event_participants.find_by!(player: @user.player).freeze_deck(deck)
    use_phone_viewport
    sign_in_as @user
  end

  teardown { ENV["MOXFIELD_USER_AGENT"] = @previous_agent }

  def size_of(selector)
    page.evaluate_script("getComputedStyle(document.querySelector(#{selector.to_json})).fontSize")
  end

  test "the deck box's fields are small on a phone, other fields keep their 16 px" do
    visit play_event_path(@event.slug)

    assert_selector ".deck-box select", visible: :all
    assert_equal "13px", size_of(".deck-box select")
    assert_equal "13px", size_of(".deck-box .deck-paste input")
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")

    visit account_path
    assert_equal "16px", size_of("input[name='user[name]']")
  end
end
