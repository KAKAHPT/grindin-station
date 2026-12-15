# frozen_string_literal: true

require "application_system_test_case"

# Admin area (owner, 2026-12-06): on a phone its tabs fold into one button that opens them as a menu from the left,
# as events and leagues do; wide screens keep the tabs. Its boxes and tables wear the tournament and league look
# (grey card, dark band, two light stripes, white writing).
class AdminLookTest < ApplicationSystemTestCase
  include SeenColour

  setup do
    TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    Audit.record("sign_in_failed", actor: users(:organizer_user))
    sign_in_as users(:admin_user)
  end

  test "on a phone the admin tabs open as a menu from the left, each with an icon" do
    use_phone_viewport
    visit admin_root_path
    assert_no_selector "nav.tabs a", visible: :visible
    assert_selector "[data-tabs-drawer-here]", text: I18n.t("admin.nav.overview")

    find("[data-tabs-drawer-open]").click
    within(".tabs-drawer") do
      assert_selector "nav.tabs-drawer-links[aria-label='#{I18n.t('admin.title')}']"
      assert_equal all("nav a").count, all("nav a svg.tab-icon").count, "every line has an icon"
      click_link I18n.t("admin.nav.accounts")
    end
    assert_selector "[data-tabs-drawer-here]", text: I18n.t("admin.nav.accounts")
    assert_selector "[data-admin-accounts]"
  end

  test "on a wide screen the admin tabs stay and the menu button is hidden" do
    visit admin_root_path
    assert_selector "nav.tabs a", text: I18n.t("admin.nav.accounts")
    assert_no_selector "[data-tabs-drawer-open]"
    # As a league page's tabs: no outlines, the open tab ends in the grey the page under it starts with.
    assert_equal "0px",
                 page.evaluate_script("getComputedStyle(document.querySelector('nav.tabs .tab-on')).borderTopWidth")
    tab = page.evaluate_script("getComputedStyle(document.querySelector('nav.tabs .tab-on')).backgroundImage")
    box = page.evaluate_script("getComputedStyle(document.querySelector('[data-admin-page]')).backgroundImage")
    assert_includes tab, "rgb(75, 81, 89)"
    assert_includes box, "rgb(75, 81, 89)"
  end

  test "the admin tables have the tournament look: grey card, dark band, light stripes, white writing" do
    visit admin_accounts_path
    assert_selector "[data-admin-accounts] tbody tr", minimum: 2
    assert_equal 0x26 + 0x2b + 0x31, seen("[data-admin-accounts] > .card-title"), "the title band"
    assert_equal 0x26 + 0x2b + 0x31, seen("[data-admin-accounts] thead th"), "the header band"
    assert_includes 245..330, seen("[data-admin-accounts] tbody tr:nth-child(1 of [data-account]) td")
    assert_includes 215..300, seen("[data-admin-accounts] tbody tr:nth-child(2 of [data-account]) td")
    assert_operator seen("[data-admin-accounts] tbody tr:nth-child(1 of [data-account]) td"), :>,
                    seen("[data-admin-accounts] tbody tr:nth-child(2 of [data-account]) td")
    assert_operator ink("[data-admin-accounts] tbody tr:nth-child(1 of [data-account]) td [data-account-name]"), :>=,
                    650
  end

  test "the overview boxes wear the same grey" do
    visit admin_root_path
    assert_equal 0x46 + 0x4b + 0x51, seen(".kpi > *:first-child")
  end

  test "on a phone a table shows its main columns and the + opens the rest under the row" do
    use_phone_viewport
    visit admin_accounts_path
    row = first("[data-admin-accounts] tbody tr[data-account]")
    email = User.find(row["data-account"]).email_address
    assert_no_text email
    table = find("[data-admin-accounts] table")
    assert_operator table.evaluate_script("this.scrollWidth - this.parentElement.clientWidth"), :<=, 1,
                    "no sideways scroll"

    row.find("[data-admin-more]").click
    assert_selector "tr[data-admin-detail]", text: email
    row.find("[data-admin-more]").click
    assert_no_text email
  end

  test "on a wide screen the tables show every column and no +" do
    visit admin_accounts_path
    assert_selector "[data-admin-accounts] thead th", text: I18n.t("admin.accounts.email").upcase
    assert_no_selector "[data-admin-more]"
  end

  test "on a phone an admin page does not scroll sideways" do
    use_phone_viewport
    [admin_root_path, admin_accounts_path, admin_events_path, admin_organizers_path, admin_modules_path,
     admin_audit_path, admin_errors_path, admin_circuits_path, admin_invitational_path].each do |path|
      visit path
      assert_selector "[data-tabs-drawer-open]"
      assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth + 1"), path
      wide = page.evaluate_script(<<~JS)
        [...document.querySelectorAll("main .overflow-x-auto")].filter((box) => box.scrollWidth > box.clientWidth + 1).length
      JS
      assert_equal 0, wide, "#{path}: no table scrolls sideways"
    end
  end

  private

  def ink(selector)
    page.evaluate_script(<<~JS)
      getComputedStyle(document.querySelector(#{selector.to_json})).color.match(/[\\d.]+/g).slice(0, 3)
        .reduce((sum, v) => sum + Number(v), 0)
    JS
  end
end
