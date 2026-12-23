# frozen_string_literal: true

require "application_system_test_case"

# The events the viewer runs or works at, on /my-events: small cards, three a row on a computer, two on a tablet, one on
# a phone (owner's option B, 2026-12-23; before, a full-width agenda with the day in a box). The whole card opens the
# event's organizer side; one without an announced date comes last.
class MyEventsStaffedCardsTest < ApplicationSystemTestCase
  NAMES = ["Late", "Soon", "To be announced",
           "cEDH PT Nationals 2027 - Weatherlight Games & Collectibles Invitational"].freeze
  DAYS = [20, 5, 1, 30].freeze

  setup do
    @user = users(:player_one)
    @events = NAMES.zip(DAYS).map { |name, days| staffed_event(name, days.days.from_now) }
    sign_in_as(@user)
  end

  test "cards in columns, soonest first, nothing outside its card" do
    [[1440, 3, "en"], [800, 2, "es"], [390, 1, "pt"], [360, 1, "es"]].each do |width, columns, locale|
      use_phone_viewport(width: width, height: 800)
      visit my_events_path(locale: locale)
      where = "#{width} #{locale}"
      assert_equal NAMES.values_at(1, 0, 3, 2), all("[data-my-staffed] .me-run-name").map(&:text), where
      lefts = page.evaluate_script("[...document.querySelectorAll('.me-run')].map((c) => " \
                                   "Math.round(c.getBoundingClientRect().left))")
      assert_equal columns, lefts.uniq.size, where
      title = box("h2")
      assert_operator box(".me-count")["bottom"], :<=, title["bottom"] + 1, "#{where}: the count on the title's line"
      assert_operator box(".me-run")["top"] - title["bottom"], :>=, 10, "#{where}: room under the title"
      assert page.evaluate_script(<<~JS), "#{where}: something sticks out of its card"
        [...document.querySelectorAll(".me-run")].every((card) => {
          const c = card.getBoundingClientRect();
          return c.height <= 150 && [...card.querySelectorAll("*")].every((el) => {
            const e = el.getBoundingClientRect();
            return e.left >= c.left - 1 && e.right <= c.right + 1 && e.bottom <= c.bottom + 1;
          });
        })
      JS
      assert page.evaluate_script("document.documentElement.scrollWidth <= innerWidth"), where
    end
  end

  test "a card says the day, the state and the role, and opens the organizer side" do
    visit my_events_path
    card = find("[data-staffed-event='#{@events[1].id}']")
    assert_includes card.text, I18n.l(@events[1].start_time, format: "%a %-d %b")
    assert_includes card.text, "Vila Nova de Gaia"
    assert_includes card.text, I18n.t("organizer.staff.roles.scorekeeper")
    within("[data-staffed-event='#{@events[2].id}']") do
      assert_selector "[data-my-day]", text: I18n.t("play.events.date_tba")
    end
    card.click
    assert_current_path organizer_tournament_path(@events[1])
  end

  test "the counts are plain numbers, not in a bubble" do
    visit my_events_path
    all(".me-count").each do |count|
      assert_equal "rgba(0, 0, 0, 0)", count.evaluate_script("getComputedStyle(this).backgroundColor")
    end
    assert_selector "[data-my-staffed] .me-count", text: "4", exact_text: true
  end

  private

  def box(css)
    find("[data-my-staffed] #{css}", match: :first).evaluate_script("this.getBoundingClientRect().toJSON()")
  end

  def staffed_event(name, start)
    event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                    state: :registration_open)
    event.update!(name: name, address: "Rua 1, Vila Nova de Gaia", date_tba: name == "To be announced",
                  start_time: start, end_time: start + 8.hours)
    EventStaff.create!(event: event, user: @user, role: "scorekeeper")
    event
  end
end
