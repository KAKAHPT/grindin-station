# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-11: on a phone a Saved row's buttons took a column beside the text and cut the event's name.
# The bookmark sits in the row's top corner and View event under the text, across the row.
class MyEventsSavedRowPhoneTest < ApplicationSystemTestCase
  setup do
    @user = User.create!(name: "Saved Phone", email_address: "saved-phone@example.com", password: "password123")
    @event = TournamentBuilder.build(players: 4, state: :registration_open,
                                     organizer: event_organizers(:standard_organizer))
    @event.update!(name: "cEDH PT Nationals 2026 Final")
    SavedEvent.create!(user: @user, event: @event)
  end

  test "the bookmark sits on top, View event under the text, and the name has the row's width" do
    use_phone_viewport
    sign_in_as(@user)
    visit my_events_path(show: "saved")

    row = find("[data-my-row='#{@event.slug}']")
    boxes = page.evaluate_script(<<~JS, row)
      (function (row) {
        var box = function (el) { var r = el.getBoundingClientRect(); return [r.left, r.top, r.right, r.bottom]; };
        return { row: box(row), name: box(row.querySelector(".me-name")), save: box(row.querySelector(".save-btn")),
                 view: box(row.querySelector(".me-acts a")) };
      })(arguments[0])
    JS
    assert_operator boxes["save"][3], :<=, boxes["view"][1], "the bookmark is above View event"
    assert_operator boxes["view"][1], :>=, boxes["name"][3] - 1, "View event is under the text"
    assert_operator boxes["view"][2] - boxes["view"][0], :>, (boxes["row"][2] - boxes["row"][0]) * 0.8
    assert_operator boxes["name"][2] - boxes["name"][0], :>, 200, "the name is no longer squeezed"
    assert_operator boxes["save"][0], :>=, boxes["name"][2] - 44, "the bookmark sits in the room the text leaves"
    assert_text "cEDH PT Nationals 2026 Final"
  end
end
