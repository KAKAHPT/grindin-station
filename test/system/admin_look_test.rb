# frozen_string_literal: true

require "application_system_test_case"

# Admin area (option A, 2026-12-16): on a computer the pages are a glass menu at the side, in
# groups, that follows the page down; from 640 px to 1023 px a glass strip of tabs; on a phone one button that opens
# them as a menu, in the same groups. The page has no box; its cards are glass with a white title over a hairline
# (no band), tables with faint stripes and white writing.
class AdminLookTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength
  include SeenColour

  setup do
    TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    Audit.record("sign_in_failed", actor: users(:organizer_user))
    sign_in_as users(:admin_user)
  end

  test "on a phone the admin tabs open as a menu in groups, each line with an icon" do
    WaitlistSignup.create!(name: "Loja do Rui", email: "rui@example.com")
    use_phone_viewport
    visit admin_root_path
    assert_no_selector "nav.tabs a", visible: :visible
    assert_no_selector "[data-admin-sidebar]", visible: :visible
    assert_selector "[data-tabs-drawer-here]", text: I18n.t("admin.nav.overview")
    assert_selector ".tabs-drawer-bar [data-admin-waiting-badge]", text: "1"
    badge = page.evaluate_script(<<~JS)
      (() => { const style = getComputedStyle(document.querySelector("[data-admin-waiting-badge]"));
               return [style.backgroundColor, style.color]; })()
    JS
    assert_equal ["rgba(0, 0, 0, 0)", "rgb(251, 146, 60)"], badge, "the number alone, with no circle"
    assert_equal 0, boxes_off_screen, "a waiting name never pushes the page past the screen"

    find("[data-tabs-drawer-open]").click
    within(".tabs-drawer") do
      assert_selector "nav.tabs-drawer-links[aria-label='#{I18n.t('admin.title')}']"
      assert_equal all("nav a").count, all("nav a svg.tab-icon").count, "every line has an icon"
      assert_equal %w[requests site system].map { |group| I18n.t("admin.nav.groups.#{group}") },
                   all("[data-tabs-group]").map(&:text)
      assert_selector "a[href='#{admin_organizers_path}'] [data-admin-badge=organizers]", text: "1"
      click_link I18n.t("admin.nav.accounts")
    end
    assert_selector "[data-tabs-drawer-here]", text: I18n.t("admin.nav.accounts")
    assert_selector "[data-admin-accounts]"
  end

  test "on a computer the pages are a glass menu at the side that follows the page down" do
    40.times { Audit.record("sign_in_failed", actor: users(:organizer_user)) }
    page.driver.browser.manage.window.resize_to(1280, 700)
    visit admin_audit_path
    assert_selector "[data-admin-sidebar]", visible: :visible
    assert_no_selector "nav.tabs a", visible: :visible
    assert_no_selector "[data-tabs-drawer-open]"
    assert_selector "[data-admin-sidebar] a[aria-current=page]", text: I18n.t("admin.nav.audit")
    assert_operator seen("[data-admin-sidebar]"), :<, 120, "dark glass"

    side = page.evaluate_script("document.querySelector('[data-admin-sidebar]').getBoundingClientRect().left")
    main = page.evaluate_script("document.querySelector('[data-admin-page]').getBoundingClientRect().left")
    assert_operator main, :>=, side + 222, "the page sits beside the menu"

    # Down to the end of the list (the menu stops with it, above the footer).
    page.execute_script(<<~JS)
      const shell = document.querySelector("[data-admin-sidebar]").parentElement.getBoundingClientRect();
      window.scrollTo({ top: window.scrollY + shell.bottom - window.innerHeight, behavior: "instant" });
    JS
    assert_operator page.evaluate_script("window.scrollY"), :>, 300, "the list is long enough to scroll"
    top = page.evaluate_script("document.querySelector('[data-admin-sidebar]').getBoundingClientRect().top")
    assert_in_delta 76, top, 2, "the menu sits under the top bar while the page goes down"
  ensure
    page.driver.browser.manage.window.resize_to(1280, 960)
  end

  test "between 640 and 1023 px the tabs are a glass strip of pills, no side menu" do
    use_phone_viewport(width: 800, height: 1000)
    visit admin_root_path
    assert_no_selector "[data-admin-sidebar]", visible: :visible
    assert_no_selector "[data-tabs-drawer-open]", visible: :visible
    assert_selector "nav.tabs a", text: I18n.t("admin.nav.accounts")
    assert_equal "0px",
                 page.evaluate_script("getComputedStyle(document.querySelector('nav.tabs .tab-on')).borderTopWidth")
    assert_operator seen("[data-admin-tabs] nav.tabs"), :<, 120, "dark glass"
    assert_equal "rgba(0, 0, 0, 0)",
                 page.evaluate_script("getComputedStyle(document.querySelector('[data-admin-page]')).backgroundColor")
    assert_equal "none",
                 page.evaluate_script("getComputedStyle(document.querySelector('[data-admin-page]')).backgroundImage")
    assert_equal 0, boxes_off_screen, "the tab strip scrolls in its row, the page never runs off the screen"
  end

  test "the admin cards are glass: a white title over a hairline, no bands, faint stripes, white writing" do
    visit admin_accounts_path
    assert_selector "[data-admin-accounts] tbody tr", minimum: 2
    assert_equal "rgba(30, 34, 39, 0.82)", style("[data-admin-accounts]", "backgroundColor")
    ["[data-admin-accounts] > .card-title", "[data-admin-accounts] thead th"].each do |selector|
      assert_equal "rgba(0, 0, 0, 0)", style(selector, "backgroundColor"), selector
      assert_equal "none", style(selector, "backgroundImage"), selector
    end
    assert_equal "rgb(255, 255, 255)", style("[data-admin-accounts] > .card-title", "color")
    assert_operator seen("[data-admin-accounts] tbody tr:nth-child(1 of [data-account]) td"), :>,
                    seen("[data-admin-accounts] tbody tr:nth-child(2 of [data-account]) td")
    assert_operator ink("[data-admin-accounts] tbody tr:nth-child(1 of [data-account]) td [data-account-name]"), :>=,
                    650
  end

  test "the overview's figures have no boxes and its cards are glass" do
    visit admin_root_path
    assert_selector "[data-admin-head] h1", text: I18n.t("admin.nav.overview")
    assert_equal "rgba(0, 0, 0, 0)", style("[data-now] > *:first-child", "backgroundColor")
    %w[[data-health] [data-upcoming] [data-people] [data-events] [data-errors]].each do |card|
      assert_equal "rgba(30, 34, 39, 0.82)", style(card, "backgroundColor"), card
    end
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
    assert_selector "[data-admin-accounts] thead th", text: I18n.t("admin.accounts.email")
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

  # The page's boxes that end past the screen's right edge (the area clips them, so the page itself never scrolls).
  def boxes_off_screen
    page.evaluate_script(<<~JS)
      [...document.querySelectorAll("[data-admin-page] > *, [data-admin-page] .card, [data-admin-tabs]")]
        .filter((box) => box.getBoundingClientRect().right > window.innerWidth + 1).length
    JS
  end

  def style(selector, property)
    page.evaluate_script("getComputedStyle(document.querySelector(#{selector.to_json})).#{property}")
  end

  def ink(selector)
    page.evaluate_script(<<~JS)
      getComputedStyle(document.querySelector(#{selector.to_json})).color.match(/[\\d.]+/g).slice(0, 3)
        .reduce((sum, v) => sum + Number(v), 0)
    JS
  end
end
