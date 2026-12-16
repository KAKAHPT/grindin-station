# frozen_string_literal: true

require "application_system_test_case"

# Organizer mode's dashboard, owner's option A (2026-12-15): the figures with no box and small; Up next as short lines
# with List · Calendar · Week; on a computer Up next on the right and the bar, the figures and the activity on the left
# (owner, 2026-12-16; it was the other way round).
class OrganizerDashboardOptionATest < ApplicationSystemTestCase
  FIGURES = <<~JS
    [...document.querySelectorAll("[data-dashboard-counters] [data-counter]")].map((counter) => {
      const box = getComputedStyle(counter);
      return [box.backgroundColor, box.borderTopWidth, box.boxShadow,
              parseFloat(getComputedStyle(counter.querySelector("b")).fontSize)];
    })
  JS

  setup do
    start = Time.zone.today.beginning_of_month
    organizer = event_organizers(:standard_organizer)
    @early = TournamentBuilder.build(players: 4, organizer: organizer)
    @late = TournamentBuilder.build(players: 4, organizer: organizer)
    @before = TournamentBuilder.build(players: 4, organizer: organizer)
    # rubocop:disable Rails/SkipsModelValidations
    @early.update_columns(start_time: (start + 2.days).in_time_zone.change(hour: 19))
    @late.update_columns(start_time: (start + 9.days).in_time_zone.change(hour: 19))
    @before.update_columns(start_time: (start - 5.days).in_time_zone.change(hour: 19))
    # rubocop:enable Rails/SkipsModelValidations
    Notification.create!(user: users(:organizer_user), kind: "judge_call", subject: @early)
    sign_in_as users(:organizer_user)
  end

  # Left, right and top of the first element the selector finds.
  def box(selector)
    page.evaluate_script("(() => { const r = document.querySelector(#{selector.to_json}).getBoundingClientRect(); " \
                         "return [r.left, r.right, r.top] })()")
  end

  test "the figures have no box and are small, on a phone and on a computer" do
    [[390, 844], [1280, 960]].each do |width, height|
      use_phone_viewport(width: width, height: height)
      visit organizer_root_path

      figures = page.evaluate_script(FIGURES)
      assert_equal 4, figures.size
      figures.each do |background, border, shadow, size|
        assert_equal "rgba(0, 0, 0, 0)", background, "a figure has a box at #{width} px"
        assert_equal "0px", border
        assert_equal "none", shadow
        assert_operator size, :<=, 18, "a figure is still large at #{width} px"
      end
    end
  end

  # Owner, 2026-12-16: Up next on the right; the bar, the figures and the activity on the left.
  test "on a computer Up next is the right column and the bar, the figures and the activity stand at its left" do
    visit organizer_root_path

    up, bar, figures, activity =
      %w[[data-dashboard-up-next] [data-dashboard-profile] [data-dashboard-counters] .od3-act].map { |sel| box(sel) }
    [bar, figures, activity].each { |side| assert_operator side[1], :<=, up[0], "#{side} is not left of Up next" }
    assert_operator bar[2], :<, figures[2]
    assert_operator figures[2], :<, activity[2]
    assert_in_delta up[2], bar[2], 1, "Up next and the bar start on the same line"
  end

  test "on a phone the activity comes before Up next and nothing runs past the screen" do
    use_phone_viewport(width: 390, height: 844)
    visit organizer_root_path

    marks = %w[[data-dashboard-profile] [data-dashboard-counters] .od3-act [data-dashboard-up-next]]
    tops = marks.map { |sel| box(sel)[2] }
    assert_equal tops.sort, tops, "bar, figures, activity, Up next"
    assert_equal page.evaluate_script("document.documentElement.clientWidth"),
                 page.evaluate_script("document.documentElement.scrollWidth"), "the page scrolls sideways"
    assert page.evaluate_script(<<~JS), "Create covers the organizer's name"
      (() => { const n = document.querySelector(".od3-name").getBoundingClientRect();
               const c = document.querySelector("[data-dashboard-create] summary").getBoundingClientRect();
               return c.left >= n.right })()
    JS
  end

  test "List, Calendar and Week; a day shows only its events; months move; the pick is kept" do
    use_phone_viewport(width: 390, height: 844)
    visit organizer_root_path
    up = find("[data-dashboard-up-next]")

    assert_selector "[data-view-panel=list] a[data-event='#{@early.id}']", visible: :visible
    up.find("button[data-view-pick=calendar]").click
    assert_no_selector "[data-view-panel=list]", visible: :visible
    month = find("[data-view-panel=calendar] [data-cal-month][data-current]", visible: :visible)

    day = @early.start_time.day.to_s
    month.find("button[data-cal-day='#{day}']").click
    shown = month.all("li[data-day]", visible: :visible).pluck("data-day")
    assert_equal [day], shown.uniq, "another day's events still show"
    assert_operator month.all("li[data-day]", visible: :all).size, :>, shown.size
    month.find("button[data-cal-day='#{day}']").click
    assert_selector "[data-cal-month][data-current] li[data-day='#{@late.start_time.day}']", visible: :visible

    month.find("button[aria-label='Previous month']").click
    previous = I18n.l(@before.start_time.to_date.beginning_of_month, format: "%B %Y")
    assert_selector "[data-cal-month]:not([hidden]) [data-cal-title]", text: previous
    assert_selector "[data-cal-month]:not([hidden]) button[aria-label='Previous month'][disabled]"

    up.find("button[data-view-pick=week]").click
    assert_selector "[data-view-panel=week] [data-week]", visible: :visible
    visit organizer_root_path
    assert_selector "button[data-view-pick=week][aria-pressed=true]"
    assert_selector "[data-view-panel=week]", visible: :visible
  end
end
