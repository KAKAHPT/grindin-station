# frozen_string_literal: true

require "test_helper"

# Save and Share in words, at the foot of an event's registration card: the banner keeps its picture clean. Whoever is
# in the event has it in My events already, and an event that is over is not saved, so there it is Share alone.
class EventSaveShareTest < ActionDispatch::IntegrationTest
  setup do
    @event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                     state: :registration_open)
    @user = User.create!(name: "Save Share", email_address: "save-share@example.com", password: "password123")
  end

  test "a visitor reads Save (it signs in first) and Share under Register, and the banner has neither" do
    get play_event_path(@event.slug)
    assert_select "[data-registration] [data-save-share]" do
      assert_select "[data-save-event='#{@event.id}'] a", text: /Save/
      assert_select "[data-share-button]", text: "Share"
    end
    assert_select ".evhead [data-save-event], .evhead [data-share-button]", count: 0
  end

  test "a player who is not in it saves it from there" do
    sign_in_as @user
    get play_event_path(@event.slug)
    assert_select "[data-save-share] [data-save-event] [aria-pressed=false]"
    post event_save_path(@event), as: :turbo_stream
    get play_event_path(@event.slug)
    assert_select "[data-save-share] [data-save-event] [aria-pressed=true]"
  end

  test "a registered player has Share alone, on the You card" do
    Registrations::Enroll.call(event: @event, player: @user.player)
    sign_in_as @user
    get play_event_path(@event.slug)
    assert_select "#you [data-save-share] [data-share-button]", text: "Share"
    assert_select "[data-save-share] [data-save-event]", count: 0
  end

  test "an event that is over is shared, not saved" do
    @event.update_columns(state: Tournament.states.fetch("finished")) # rubocop:disable Rails/SkipsModelValidations
    get play_event_path(@event.slug)
    assert_select "[data-save-share] [data-share-button]"
    assert_select "[data-save-share] [data-save-event]", count: 0
  end

  test "the organizer's preview has no Save to press" do
    sign_in_as event_organizers(:standard_organizer).user
    get preview_organizer_tournament_path(@event)
    assert_select "[data-save-share] [data-share-button]"
    assert_select "[data-save-event]", count: 0
  end

  test "a league with no registration card has them at the end of About" do
    league = LeagueBuilder.build(players: 2, organizer: event_organizers(:standard_organizer),
                                 state: :registration_open, start_time: 2.days.from_now, end_time: 1.month.from_now)
    league.update!(play_mode: "pickup")
    get league_path(league.slug)
    assert_select "[data-about] [data-save-share] [data-save-event='#{league.id}']", count: 1
    assert_select "[data-about] [data-save-share] [data-share-button]", count: 1
  end

  test "a league's page has them in its registration card too" do
    league = LeagueBuilder.build(players: 2, organizer: event_organizers(:standard_organizer),
                                 state: :registration_open, start_time: 2.days.from_now, end_time: 1.month.from_now)
    get league_path(league.slug)
    assert_select "[data-league-registration] [data-save-share]" do
      assert_select "[data-save-event='#{league.id}']"
      assert_select "[data-share-button]"
    end
    league.event_participants.first.update!(player: @user.player)
    sign_in_as @user
    get league_path(league.slug)
    assert_select "[data-league-registration] [data-save-share] [data-share-button]"
    assert_select "[data-save-share] [data-save-event]", count: 0
  end

  private

  def sign_in_as(user)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end
end
