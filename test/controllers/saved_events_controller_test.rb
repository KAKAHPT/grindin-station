# frozen_string_literal: true

require "test_helper"

# Owner, 2026-12-09: a save button on events; saved ones go to the Saved tab of /my-events.
class SavedEventsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:player_one)
    @event = events(:medium_tournament)
  end

  def sign_in(user = @user)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end

  test "saving and unsaving a visible event" do
    sign_in
    post event_save_path(@event), as: :turbo_stream
    assert_response :success
    assert SavedEvent.exists?(user: @user, event: @event)
    assert_match %(targets="[data-save-event=&quot;#{@event.id}&quot;]"), response.body
    assert_match 'aria-pressed="true"', response.body

    delete event_save_path(@event), as: :turbo_stream
    assert_not SavedEvent.exists?(user: @user, event: @event)
    assert_match 'aria-pressed="false"', response.body
  end

  test "saving twice keeps one row" do
    sign_in
    2.times { post event_save_path(@event), as: :turbo_stream }
    assert_equal 1, SavedEvent.where(user: @user, event: @event).count
  end

  test "without Turbo it goes back to the page" do
    sign_in
    post event_save_path(@event), headers: { "HTTP_REFERER" => events_url }
    assert_redirected_to events_url
  end

  test "a visitor is sent to sign in" do
    post event_save_path(@event)
    assert_redirected_to new_session_path
    assert_equal 0, SavedEvent.count
  end

  test "a draft or canceled event cannot be saved" do
    sign_in
    %w[draft canceled].each do |state|
      @event.update_column(:state, Tournament.states.fetch(state)) # rubocop:disable Rails/SkipsModelValidations
      post event_save_path(@event), as: :turbo_stream
      assert_response :not_found
    end
    assert_equal 0, SavedEvent.count
  end

  test "a league can be saved" do
    sign_in
    league = LeagueBuilder.build(players: 0, organizer: event_organizers(:standard_organizer))
    league.update_column(:state, League.states.fetch("registration_open")) # rubocop:disable Rails/SkipsModelValidations
    post event_save_path(league), as: :turbo_stream
    assert SavedEvent.exists?(user: @user, event: league)
  end

  test "the ticket and the event page show the button, pressed once saved" do
    sign_in
    SavedEvent.create!(user: @user, event: @event)
    get events_path(view: "grid")
    assert_select "[data-ticket-foot] [data-save-event='#{@event.id}'] [aria-pressed=true]"
    get play_event_path(@event.slug)
    assert_select ".evhead [data-save-event='#{@event.id}'] [aria-pressed=true]"
  end

  test "a visitor's button leads to sign in" do
    get play_event_path(@event.slug)
    assert_select ".evhead [data-save-event='#{@event.id}'] a[href=?]",
                  new_session_path(return_to: play_event_path(@event.slug))
  end
end
