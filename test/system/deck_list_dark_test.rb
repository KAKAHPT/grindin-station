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

  # The list of My decks is the site's own dark list, on every browser.
  test "the deck list opens dark under its field" do
    Registrations::Enroll.call(event: @event, player: @user.player)
    sign_in_as @user
    visit play_event_path(@event.slug)
    arrow = page.evaluate_script(<<~JS)
      getComputedStyle(document.querySelector("[data-you] .deck-pick select")).backgroundImage
    JS
    assert_match(/svg/, arrow, "the field shows it opens a list")
    find("[data-you] .deck-pick select").click
    assert_selector "[data-choice-list] [role=option]", text: "4CP"
    looks = page.evaluate_script(<<~JS)
      (() => {
        const list = document.querySelector("[data-choice-list] > div"), field = document.querySelector("[data-you] .deck-pick select");
        const style = getComputedStyle(list);
        return [style.backgroundColor, style.color, list.getBoundingClientRect().top >= field.getBoundingClientRect().bottom];
      })()
    JS
    assert_equal ["rgb(31, 35, 40)", "rgb(255, 255, 255)", true], looks
    find("[data-choice-list] [role=option]", text: "4CP").click
    assert_selector "[data-you] .deck-prev", text: "4CP"
  end
end
