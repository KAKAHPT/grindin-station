# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-07, on a phone: on /my-events the "Manage event" button of an event the viewer runs or works at sat
# off to the right of its ticket. It sits in the middle.
class MyEventsManageButtonTest < ApplicationSystemTestCase
  setup do
    @event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                     state: :registration_open)
    @user = users(:player_one)
    EventStaff.create!(event: @event, user: @user, role: "scorekeeper")
  end

  test "Manage event sits in the middle of its ticket on a phone and on a computer" do
    sign_in_as(@user)
    [[375, 812], [1280, 800]].each do |width, height|
      use_phone_viewport(width: width, height: height)
      visit my_events_path
      button = "[data-staffed-event='#{@event.id}'] .lp-evr-act a"
      assert_selector button
      off = page.evaluate_script(<<~JS)
        (() => {
          const b = document.querySelector("#{button}").getBoundingClientRect();
          const t = document.querySelector("[data-staffed-event='#{@event.id}']").getBoundingClientRect();
          return Math.abs((b.left + b.right) / 2 - (t.left + t.right) / 2);
        })()
      JS
      assert_operator off, :<=, 2, "Manage event is #{off}px off the middle at #{width}px"
    end
  end
end
