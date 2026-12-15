# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-15: in the list view (Events and My events) the bookmark sat over Register and took its room; on a
# computer it now follows the event's name. Phones keep it where it was, beside the buttons.
class SaveBesideNameTest < ApplicationSystemTestCase
  setup do
    @user = User.create!(name: "Saver", email_address: "saver@example.com", password: "password123")
    @event = TournamentBuilder.build(players: 4, state: :registration_open,
                                     organizer: event_organizers(:standard_organizer))
  end

  PLACE = <<~JS
    (function (row) {
      var shown = function (el) { return el && el.getBoundingClientRect().width > 0; };
      var marks = Array.prototype.filter.call(row.querySelectorAll(".save-btn"), shown);
      if (marks.length !== 1) return { count: marks.length };
      var mark = marks[0], title = row.querySelector("h3"), link = title.querySelector("a");
      var m = mark.getBoundingClientRect(), a = link.getBoundingClientRect();
      return { count: 1, inTitle: title.contains(mark), afterName: m.left >= a.right - 1,
               level: Math.abs((m.top + m.bottom) / 2 - (a.top + a.bottom) / 2) < 6 };
    })(arguments[0])
  JS

  test "computer: on an Events list row the bookmark follows the name, once" do
    visit events_path(view: "list")
    place = page.evaluate_script(PLACE, find("[data-event-row][data-upcoming-event='#{@event.slug}']"))

    assert_beside_name place
  end

  test "computer: on a My events Saved row the bookmark follows the name, once, and still saves" do
    SavedEvent.create!(user: @user, event: @event)
    sign_in_as(@user)
    visit my_events_path(show: "saved", view: "list")
    row = find("[data-my-row='#{@event.slug}']")

    assert_beside_name page.evaluate_script(PLACE, row)
    row.find("h3 .save-btn").click
    assert_selector "[data-my-row='#{@event.slug}'] h3 .save-btn[aria-pressed=false]"
    assert_not SavedEvent.exists?(user: @user, event: @event)
  end

  def assert_beside_name(place)
    assert_equal 1, place["count"], "one bookmark in sight"
    assert place["inTitle"], "in the title"
    assert place["afterName"], "after the name"
    assert place["level"], "level with the name"
  end

  test "phone: the Events list row keeps the bookmark among its buttons" do
    use_phone_viewport
    visit events_path(view: "list")
    row = find("[data-event-row][data-upcoming-event='#{@event.slug}']")
    place = page.evaluate_script(PLACE, row)

    assert_equal 1, place["count"]
    assert_not place["inTitle"], "the phone's bookmark stays out of the title"
    assert row.find("[data-row-actions] .save-btn").visible?
  end
end
