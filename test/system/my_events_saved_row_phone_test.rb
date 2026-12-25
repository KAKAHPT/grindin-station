# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-11: on a phone a Saved row's buttons took a column beside the text and cut the event's name.
# The name wraps whole beside the cover (pick A, 2026-12-14); since 2026-12-24 the whole row opens the event, so no
# button: the bookmark over a white arrow at the row's right end, level with the cover.
class MyEventsSavedRowPhoneTest < ApplicationSystemTestCase
  setup do
    @user = User.create!(name: "Saved Phone", email_address: "saved-phone@example.com", password: "password123")
    @event = TournamentBuilder.build(players: 4, state: :registration_open,
                                     organizer: event_organizers(:standard_organizer))
    @event.update!(name: "cEDH PT Nationals 2026 Final")
    SavedEvent.create!(user: @user, event: @event)
  end

  test "the name shows whole; the bookmark and the arrow sit at the row's right end" do
    use_phone_viewport
    sign_in_as(@user)
    visit my_events_path(show: "saved")

    row = find("[data-my-row='#{@event.slug}']")
    boxes = page.evaluate_script(<<~JS, row)
      (function (row) {
        var box = function (el) { var r = el.getBoundingClientRect(); return [r.left, r.top, r.right, r.bottom]; };
        return { row: box(row), name: box(row.querySelector(".me-name")), save: box(row.querySelector(".me-go .save-btn")),
                 arrow: box(row.querySelector(".row-go")), cover: box(row.querySelector(".me-th")),
                 cut: row.querySelector("h3").scrollWidth > row.querySelector("h3").clientWidth };
      })(arguments[0])
    JS
    assert_no_selector "[data-my-row] .btn"
    assert_not boxes["cut"], "the name is cut"
    assert_operator boxes["save"][0], :>=, boxes["name"][2], "the bookmark is beside the text"
    assert_operator boxes["arrow"][1], :>=, boxes["save"][3], "the arrow is under the bookmark"
    assert_operator boxes["arrow"][3], :<=, boxes["cover"][3] + 12, "level with the cover, no line of its own"
    assert_operator boxes["save"][2], :<=, boxes["row"][2], "inside the row"
    assert_text "cEDH PT Nationals 2026 Final"
  end
end
