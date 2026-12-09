# frozen_string_literal: true

require "test_helper"

class SavedEventTest < ActiveSupport::TestCase
  test "one save per user and event" do
    event = events(:medium_tournament)
    SavedEvent.create!(user: users(:player_one), event: event)
    assert_not SavedEvent.new(user: users(:player_one), event: event).valid?
  end

  test "deleting the event or the user deletes the save" do
    event = Tournament.create!(name: "Gone Cup", event_organizer: event_organizers(:standard_organizer),
                               start_time: 1.week.from_now, end_time: 2.weeks.from_now)
    user = User.create!(email_address: "saver@example.com", password: "password123", name: "Saver")
    first = SavedEvent.create!(user: users(:player_one), event: event)
    second = SavedEvent.create!(user: user, event: events(:small_tournament))
    event.destroy!
    user.destroy!
    assert_not SavedEvent.exists?(first.id)
    assert_not SavedEvent.exists?(second.id)
  end
end
