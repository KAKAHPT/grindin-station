# frozen_string_literal: true

require "application_system_test_case"

# The List rows of "Events I play in" look like the /events list rows. A 16:9 cover in
# front, the viewer's state over the name (Registered in amber, Decklist missing in orange), the date, the players
# large with a bar, the buttons stacked at the right.
class MyEventsRowsLookTest < ApplicationSystemTestCase
  setup do
    @user = User.create!(name: "Rows Look", email_address: "rows-look@example.com", password: "password123")
    organizer = event_organizers(:standard_organizer)
    @capped = TournamentBuilder.build(players: 6, organizer: organizer, state: :registration_open)
    @capped.update!(name: "Lisboa Open", maximum_participants: 32, address: "Rua Augusta 10, Lisboa",
                    start_time: 3.days.from_now, end_time: 3.days.from_now + 8.hours)
    @open = TournamentBuilder.build(players: 4, organizer: organizer, state: :registration_open)
    @open.update!(name: "Coimbra Open Winter Championship of the North", address: "Praça da República 2, Coimbra",
                  start_time: 9.days.from_now, end_time: 9.days.from_now + 8.hours)
    [@capped, @open].each { |event| Registrations::Enroll.call(event: event, player: @user.player) }
    @capped.event_participants.find_by!(player: @user.player).update!(decklist: "https://moxfield.com/decks/abc")
  end

  test "on a computer a row is the events list row: cover, state over the name, date, players, stacked buttons" do
    page.driver.browser.manage.window.resize_to(1280, 900)
    sign_in_as(@user)
    visit my_events_path

    capped = row_look(@capped)
    open = row_look(@open)
    assert_in_delta 200, capped["cover"][2] - capped["cover"][0], 2, "the cover is 200 px wide"
    assert_in_delta 16.0 / 9, (capped["cover"][2] - capped["cover"][0]) / (capped["cover"][3] - capped["cover"][1]),
                    0.05
    assert_equal "20px", capped["nameSize"]
    assert_equal ["rgb(148, 201, 168)"], capped["states"].pluck("color"), "Registered in light green, nothing else"
    assert_equal ["rgb(148, 201, 168)", "rgb(251, 146, 60)"], open["states"].pluck("color")
    assert_operator open["states"][0]["bottom"], :<=, open["name"][1] + 1, "the state sits over the name"
    assert_operator open["date"][0], :>, open["name"][2] - 1, "the date comes after the name"
    assert_operator open["players"][0], :>, open["date"][2], "then the players"
    lefts = open["buttons"].map(&:first).uniq
    assert_equal 1, lefts.size, "the buttons stand one under the other"
    assert_operator open["buttons"].first[0], :>, open["players"][2]
    assert_no_selector ".me-rw-h"
    assert_equal page.evaluate_script("document.documentElement.clientWidth"),
                 page.evaluate_script("document.documentElement.scrollWidth")
  end

  private

  def row_look(event) # rubocop:disable Metrics/MethodLength
    page.evaluate_script(<<~JS)
      (() => { const row = document.querySelector("[data-my-row='#{event.slug}']");
               const box = (el) => { const r = el.getBoundingClientRect(); return [r.left, r.top, r.right, r.bottom]; };
               const h3 = row.querySelector(".me-name h3");
               return { cover: box(row.querySelector(".me-th")), name: box(h3),
                        nameSize: getComputedStyle(h3).fontSize, nameWhole: h3.scrollWidth <= h3.clientWidth,
                        states: [...row.querySelectorAll(".me-sts > *")].map((el) =>
                          ({ color: getComputedStyle(el).color, bottom: el.getBoundingClientRect().bottom })),
                        date: box(row.querySelector(".me-dt")), players: box(row.querySelector(".me-pl")),
                        buttons: [...row.querySelectorAll(".me-acts a, .me-acts button:not(dialog *)")].map(box) }; })()
    JS
  end
end
