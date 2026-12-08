# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-07, on a phone: on /my-events the "Manage event" button of an event the viewer runs or works at sat
# off its ticket. Since 2026-12-08 those events are an agenda by month (option C): the button stays inside its card,
# on a phone and on a computer, and leads to the organizer's side.
class MyEventsManageButtonTest < ApplicationSystemTestCase
  setup do
    @event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                     state: :registration_open)
    @user = users(:player_one)
    EventStaff.create!(event: @event, user: @user, role: "scorekeeper")
  end

  test "Manage event stays inside its agenda card on a phone and on a computer" do
    sign_in_as(@user)
    [[375, 812], [1280, 800]].each do |width, height|
      use_phone_viewport(width: width, height: height)
      visit my_events_path
      card = "[data-staffed-event='#{@event.id}'] .me-ag-c"
      button = "#{card} > a[href='#{organizer_tournament_path(@event)}']"
      assert_selector button, text: I18n.t("my_events.manage")
      out = page.evaluate_script(<<~JS)
        (() => {
          const b = document.querySelector(#{button.to_json}).getBoundingClientRect();
          const c = document.querySelector(#{card.to_json}).getBoundingClientRect();
          return Math.max(c.left - b.left, b.right - c.right, 0);
        })()
      JS
      assert_operator out, :<=, 0, "Manage event sticks #{out}px out of its card at #{width}px"
    end
  end
end
