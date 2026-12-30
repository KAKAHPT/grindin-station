# frozen_string_literal: true

require "application_system_test_case"

# The events the viewer runs or works at, on a phone's /my-events: one line each under the state they are in.
class MyEventsStaffedLinesTest < ApplicationSystemTestCase
  include StaffedEvents

  GROUPS = { "live" => 1, "open" => 2, "draft" => 1 }.freeze

  test "a phone: one line each under its state, what is being played first" do
    @events[0].update_columns(state: Tournament.states[:swiss]) # rubocop:disable Rails/SkipsModelValidations
    @events[3].update_columns(state: Tournament.states[:draft]) # rubocop:disable Rails/SkipsModelValidations
    [390, 360].product(%w[en pt es]).each do |width, locale|
      use_phone_viewport(width: width, height: 800)
      visit my_events_path(locale: locale)
      where = "#{width} #{locale}"
      assert_no_selector ".me-run"
      titles =
        GROUPS.map do |group, count|
          "#{I18n.t("my_events.staffed_states.#{group}", locale: locale)} #{count}"
        end
      assert_equal titles, all("[data-staffed-state]").map { |title| title.text.squish }, where
      assert_equal NAMES.values_at(0, 1, 2, 3), all("[data-staffed-line] h4").map(&:text), where
      assert page.evaluate_script(<<~JS), "#{where}: a line sticks out or is too low for a finger"
        [...document.querySelectorAll("[data-staffed-line]")].every((line) => {
          const box = line.getBoundingClientRect();
          return box.height >= 44 && box.left >= 0 && box.right <= innerWidth &&
            [...line.querySelectorAll("*")].every((el) => el.getBoundingClientRect().right <= innerWidth);
        })
      JS
    end
  end

  test "a phone's line says the round only while it is played, and opens the organizer side from anywhere" do
    @events[0].update_columns(state: Tournament.states[:swiss]) # rubocop:disable Rails/SkipsModelValidations
    use_phone_viewport
    visit my_events_path
    playing = find("[data-staffed-line='#{@events[0].id}']")
    assert_includes playing.text, I18n.t("play.events.state.swiss", number: 1)
    line = find("[data-staffed-line='#{@events[1].id}']")
    assert_not_includes line.text, I18n.t("play.events.state.registration_open"), "the title over it says so"
    assert_includes line.text, I18n.l(@events[1].start_time, format: "%a %-d %b")
    assert_includes line.text, I18n.t("organizer.staff.roles.scorekeeper")
    line.click
    assert_current_path organizer_tournament_path(@events[1])
  end
end
