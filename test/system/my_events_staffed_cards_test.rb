# frozen_string_literal: true

require "application_system_test_case"

# The events the viewer runs or works at, on /my-events: small cards, three a row on a computer and two on a tablet; a
# phone has lines (my_events_staffed_lines_test). The whole card opens the event's organizer side; one without an
# announced date comes last. No colour but the soft green of what is being played.
class MyEventsStaffedCardsTest < ApplicationSystemTestCase
  include StaffedEvents

  test "cards in columns, soonest first, nothing outside its card" do
    [[1440, 3, "en"], [800, 2, "es"], [640, 1, "pt"]].each do |width, columns, locale|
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
      assert_no_selector "[data-staffed-line]"
    end
  end

  test "only what is being played has a colour" do
    @events[0].update_columns(state: Tournament.states[:swiss]) # rubocop:disable Rails/SkipsModelValidations
    @events[3].update_columns(state: Tournament.states[:registration_closed]) # rubocop:disable Rails/SkipsModelValidations
    grey = ["rgb(201, 206, 213)"]
    [[1440, "[data-staffed-event='%s'] .me-run-line, [data-staffed-event='%s'] .me-run-line *"],
     [390, "[data-staffed-line='%s'] p, [data-staffed-line='%s'] p *"]].each do |width, css|
      use_phone_viewport(width: width, height: 800)
      visit my_events_path
      colours =
        @events.map do |event|
          all(format(css, event.id, event.id)).map { |el| el.evaluate_script("getComputedStyle(this).color") }.uniq
        end
      assert_equal [grey + ["rgb(148, 201, 168)"], grey, grey, grey], colours, "#{width} px"
    end
  end

  test "the viewer's role is said only when it is not organizer" do
    EventStaff.where(event: @events[1], user: @user).update_all(role: "organizer") # rubocop:disable Rails/SkipsModelValidations
    [1440, 390].each do |width|
      use_phone_viewport(width: width, height: 800)
      visit my_events_path
      assert_selector "[data-my-role]", count: 3, text: I18n.t("organizer.staff.roles.scorekeeper")
      assert_no_selector "[data-my-role=organizer]"
    end
  end

  test "a card says the day, the state and the role, and opens the organizer side" do
    visit my_events_path
    card = find("[data-staffed-event='#{@events[1].id}']")
    assert_includes card.text, I18n.l(@events[1].start_time, format: "%a %-d %b")
    assert_includes card.text, "Vila Nova de Gaia"
    assert_includes card.text, I18n.t("organizer.staff.roles.scorekeeper")
    assert_selector "[data-staffed-event='#{@events[2].id}']", text: I18n.t("play.events.date_tba")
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
end
