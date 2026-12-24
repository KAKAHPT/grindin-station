# frozen_string_literal: true

require "application_system_test_case"

# The league's decklist and commander fields are white with black text on phones and computers (2026-12-08).
class LeagueDeckFieldsTest < ApplicationSystemTestCase
  setup do
    @league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                  state: :registration_open)
    @user = User.create!(name: "Nova Jogadora", email_address: "nova@example.com", password: "password123",
                         confirmed_at: Time.current)
    sign_in_as @user
  end

  # Sign up first, the deck after (owner, 2026-12-10: no deck fields on the sign-up).
  test "sign up, then give a decklist in the registered box, light on a phone and a computer" do
    use_phone_viewport
    visit league_path(@league)
    within(first("form[data-registration=open]")) do
      assert_no_selector "[data-league-deck]"
      click_on I18n.t("leagues.registration.register")
    end
    assert_text I18n.t("leagues.registration.notices.registered")
    within(first("form[data-league-deck-form]")) do
      assert_light first("[data-league-deck] .field-input")
      first("input[name='event_participant[decklist]']").fill_in(with: "https://moxfield.com/decks/abc123")
      click_on I18n.t("play.events.save")
    end
    # The deck save's own notice: the page refreshes by morph, so the sign-up's notice is still on screen and does
    # not prove the save has landed.
    assert_selector "[data-flash=bell_notice]", text: I18n.t("flash.bell.decklist_saved", event: @league.name)
    assert_equal "https://moxfield.com/decks/abc123", @league.event_participants.find_by!(player: @user.player).decklist

    page.driver.browser.manage.window.resize_to(1400, 1000)
    visit league_path(@league)
    find("[data-league-deck-summary]", match: :first).click
    field = first("form[data-league-deck-form] input[name='event_participant[decklist]']")
    assert_equal "https://moxfield.com/decks/abc123", field.value
    assert_light field
  end

  # Owner, 2026-12-23: a deck already given can be put away, on every screen; without one the box is simply there.
  test "a deck already given folds behind a line with a +, on a phone and a computer" do
    Registrations::Enroll.call(event: @league, player: @user.player)
    entry = @league.event_participants.find_by!(player: @user.player)
    field = "[data-league-deck-form] input[name='event_participant[decklist]']"
    visit league_path(@league)
    assert_no_selector "[data-league-deck-summary]"
    assert_selector field

    entry.update!(decklist: "https://moxfield.com/decks/abc123", deck_snapshot: { "name" => "Blue Farm" })
    [[390, 844], [1400, 1000]].each do |width, height|
      page.driver.browser.manage.window.resize_to(width, height)
      visit league_path(@league)
      line = find("[data-league-deck-summary]", match: :first)
      assert_equal ["#{I18n.t('play.events.decklist_submitted')} Blue Farm"], [line.text.squish]
      assert_no_selector field
      line.click
      assert_selector field
      line.click
      assert_no_selector field
    end
  end

  private

  def assert_light(field)
    assert_equal "rgb(255, 255, 255)", field.evaluate_script("getComputedStyle(this).backgroundColor")
    assert_equal "rgb(17, 19, 21)", field.evaluate_script("getComputedStyle(this).color")
  end
end
