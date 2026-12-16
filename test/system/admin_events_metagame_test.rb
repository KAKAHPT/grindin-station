# frozen_string_literal: true

require "application_system_test_case"

# Admin → Events, Metagame column (owner, 2026-12-16): each cEDH tournament has one button, Exclude, which leaves it
# out of the site's Metagame page; Excluded (pressed, a red dot) takes it back. The ten columns fit a 1440 px screen
# in every language without scrolling sideways, and the tier menu never shrinks under its text.
class AdminEventsMetagameTest < ApplicationSystemTestCase
  setup do
    @event = events(:finished_tournament)
    sign_in_as users(:admin_user)
  end

  test "an admin excludes a tournament from the metagame and takes it back from its row" do
    use_phone_viewport(width: 1440, height: 1000)
    visit admin_events_path(locale: "pt")

    within("tr[data-event='#{@event.id}']") { click_button I18n.t("admin.events.metagame_exclude", locale: :pt) }

    assert_selector "tr[data-event='#{@event.id}'] button[data-metagame-excluded][aria-pressed=true]",
                    text: I18n.t("admin.events.metagame_excluded", locale: :pt)
    assert @event.reload.metagame_excluded

    find("tr[data-event='#{@event.id}'] button[data-metagame-include]").click

    assert_selector "tr[data-event='#{@event.id}'] button[data-metagame-exclude][aria-pressed=false]"
    assert_not @event.reload.metagame_excluded
  end

  test "at 1440 px the nine columns fit in every language and the tier menu keeps its width" do
    @event.update_columns(metagame_excluded: true) # rubocop:disable Rails/SkipsModelValidations
    use_phone_viewport(width: 1440, height: 1000)
    %w[en pt es].each do |locale|
      visit admin_events_path(locale: locale)

      assert_operator sideways, :<=, 1, "#{locale}: the table does not scroll sideways"
      assert_operator narrowest_tier_menu, :>=, 90, "#{locale}: the tier menu shows its text"
      assert_selector "[data-admin-events] thead th", text: I18n.t("admin.events.metagame", locale: locale).upcase
    end
  end

  test "on a smaller computer the table scrolls inside its card instead of squeezing the tier menu" do
    visit admin_events_path(locale: "es")

    assert_operator narrowest_tier_menu, :>=, 90
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth + 1")
  end

  test "on a phone the Metagame button is under the row's +" do
    use_phone_viewport
    visit admin_events_path

    row = find("tr[data-event='#{@event.id}']")
    assert_no_selector "button[data-metagame-exclude]", visible: :visible
    row.find("[data-admin-more]").click

    assert_selector "tr[data-admin-detail] button[data-metagame-exclude]", visible: :visible
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth + 1")
  end

  private

  def sideways
    page.evaluate_script(<<~JS)
      (() => { const table = document.querySelector("[data-admin-events] table"); return table.scrollWidth - table.parentElement.clientWidth })()
    JS
  end

  def narrowest_tier_menu
    page.evaluate_script(<<~JS)
      Math.min(...[...document.querySelectorAll("[data-admin-events] tbody tr[data-event] select")].map((menu) => menu.getBoundingClientRect().width))
    JS
  end
end
