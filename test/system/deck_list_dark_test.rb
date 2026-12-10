# frozen_string_literal: true

require "application_system_test_case"

class DeckListDarkTest < ApplicationSystemTestCase
  setup do
    @previous_agent = ENV.fetch("MOXFIELD_USER_AGENT", nil)
    ENV["MOXFIELD_USER_AGENT"] = "MoxKey; test"
    @event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                     state: :registration_open)
    @user = User.create!(name: "Deck Player", email_address: "deck-#{SecureRandom.hex(4)}@example.com",
                         password: "password123", confirmed_at: Time.current)
    @user.decks.create!(moxfield_id: "jrEYWVwmNkmcu1ykoAIHBg", name: "4CP", state: "ready",
                        data: decks(:four_c_p).data, imported_at: 1.hour.ago)
  end

  teardown { ENV["MOXFIELD_USER_AGENT"] = @previous_agent }

  # The list of My decks opens dark with white letters, under the field, in browsers that let a page style it
  # (owner, 2026-12-10; Safari and iPhones keep the system's list).
  test "the deck list opens dark under its field" do
    Registrations::Enroll.call(event: @event, player: @user.player)
    sign_in_as @user
    visit play_event_path(@event.slug)
    find("[data-you] .deck-pick select").click
    looks = page.evaluate_script(<<~JS)
      [getComputedStyle(document.querySelector(".deck-pick select")).appearance,
       getComputedStyle(document.querySelector(".deck-pick select"), "::picker(select)").backgroundColor,
       getComputedStyle(document.querySelector(".deck-pick select"), "::picker(select)").color,
       getComputedStyle(document.querySelectorAll(".deck-pick select option")[1]).outlineStyle]
    JS
    assert_equal ["base-select", "rgb(43, 48, 54)", "rgb(255, 255, 255)", "none"], looks
  end
end
