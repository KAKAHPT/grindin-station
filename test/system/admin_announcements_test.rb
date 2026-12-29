# frozen_string_literal: true

require "application_system_test_case"

# Admin → Notices, the strip at the top of the site and Admin → Organizers in a browser (2026-12-26).
class AdminAnnouncementsTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength
  setup { @admin = users(:admin_user) }

  test "a strip is shown at once, closed for good on this device, and Back does not bring it again" do
    sign_in_as @admin
    visit admin_announcements_path
    fill_in "announcement[body_en]", with: "The site will be down today, from 23:00 to 23:20."
    click_button "Show notice"
    assert_selector "[data-site-notice]", text: "The site will be down today"

    visit events_path
    assert_selector "[data-site-notice]"
    page.execute_script("Turbo.visit(#{rankings_path.to_json})")
    assert_current_path rankings_path, ignore_query: true
    find("[data-site-notice] button").click
    assert_no_selector "[data-site-notice]"
    page.go_back
    assert_current_path events_path, ignore_query: true
    assert_no_selector "[data-site-notice]"
    visit root_path
    assert_no_selector "[data-site-notice]"
  end

  test "the bell has no kind nor hours, says how many people it reaches and asks before it goes" do
    count = Announcement.recipients("organizers").count
    sign_in_as @admin
    visit admin_announcements_path
    assert_button "Show notice"
    find("label", text: "Bell", exact_text: true).click
    assert_no_field "announcement[starts_at]"
    assert_no_text "Good news"
    find("label", text: "Organizers", exact_text: true).click
    fill_in "announcement[body_en]", with: "Leagues have tables of three."
    button = "Send to #{count} #{'organizer'.pluralize(count)}"

    dismiss_confirm { click_button button }
    assert_equal 0, Announcement.count
    accept_confirm { click_button button }
    assert_text "Notice sent to #{count}"
    assert_equal count, Notification.where(kind: "announcement").count
  end

  test "one organizer is picked from the list, which only shows for organizers, and named before it goes" do
    EventOrganizer.create!(user: users(:player_two), name: "Coimbra Cup")
    sign_in_as @admin
    use_phone_viewport(width: 390, height: 844)
    visit admin_announcements_path
    assert_no_field "announcement[recipient_id]"
    find("label", text: "Bell", exact_text: true).click
    find("label", text: "Organizers", exact_text: true).click
    find_by_id("announcement_recipient_id_text").click
    assert_operator all(".pk-row").size, :>, 1, "every organizer, before anything is typed"
    find_by_id("announcement_recipient_id_text").send_keys("coimbar")
    find(".pk-row", text: "Coimbra Cup").click
    fill_in "announcement[body_en]", with: "Your event is on the home page."
    accept_confirm("Send this notice to Coimbra Cup") { click_button "Send to 1 organizer" }

    assert_text "Notice sent to 1 person."
    assert_equal [users(:player_two).id], Notification.where(kind: "announcement").pluck(:user_id)
  end

  test "an organizer's line opens from anywhere to the request, on a computer and a phone" do
    organizer = EventOrganizer.create!(user: users(:player_two))
    WaitlistSignup.create!(name: "Two", email: users(:player_two).email_address, approved_at: 1.day.ago, kind: "store",
                           description: "We opened the store in March and play cEDH on Fridays.")
    sign_in_as @admin
    [nil, { width: 390, height: 844 }].each do |phone|
      use_phone_viewport(**phone) if phone
      visit admin_organizers_path(show: "no_events")
      row = find("[data-organizer='#{organizer.id}']")
      assert_no_text "We opened the store in March"
      row.find("summary").click(x: 60, y: 0)
      assert_text "We opened the store in March"
      assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=,
                      page.evaluate_script("window.innerWidth")
    end

    accept_confirm { click_button "Take access away" }
    assert_text "Organizer access taken away."
    assert_predicate organizer.reload, :suspended?
  end

  test "with the strip in sight the phone menu still ends inside the screen, its language buttons in reach" do
    use_phone_viewport(width: 390, height: 600)
    create_strip
    [false, true].each do |strip|
      Announcement.update_all(taken_down_at: (Time.current unless strip)) # rubocop:disable Rails/SkipsModelValidations
      visit events_path
      assert_selector "[data-site-notice]", count: strip ? 1 : 0
      find(".topbar-burger").click
      assert_selector ".topbar-panel[data-open=true]"
      bottom, language = page.evaluate_script(<<~JS)
        ((panel) => { panel.scrollTo(0, 9999); return [panel, panel.querySelector(".lang button")] })(
          document.querySelector(".topbar-panel")).map((box) => box.getBoundingClientRect().bottom)
      JS
      assert_in_delta 600, bottom, 1, "strip: #{strip}"
      assert_operator language, :<=, 600, "strip: #{strip}"
    end
  end

  test "a page that refreshes itself keeps the open menu inside the screen" do
    create_strip
    use_phone_viewport(width: 390, height: 600)
    event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                    state: :registration_open)
    visit play_event_path(event.slug)
    find(".topbar-burger").click
    assert_selector ".topbar-panel[data-open=true]"
    page.execute_script("window.morphed = false;" \
                        "addEventListener('turbo:render', () => { window.morphed = true });" \
                        "Turbo.session.refresh(location.href)")
    page.document.synchronize(5) { page.evaluate_script("window.morphed") || raise(Capybara::ElementNotFound) }
    assert_selector ".topbar-panel[data-open=true]"
    assert_in_delta 600, page.evaluate_script("document.querySelector('.topbar-panel').getBoundingClientRect().bottom"),
                    1
  end

  test "the strip leaves every page inside the screen, from the narrowest phone to a computer" do
    Announcement.create!(place: "top", audience: "everyone", kind: "good",
                         starts_at: 1.minute.ago, ends_at: 1.hour.from_now,
                         body_en: "Averylongwordthatnobodywouldwrite" * 3, link: "https://example.com")
    [320, 390, 844, 1280].each do |width|
      page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: width, height: 800,
                                                                            deviceScaleFactor: 1, mobile: width < 900)
      visit events_path
      close, bar, words = page.evaluate_script(<<~JS)
        [document.querySelector("[data-site-notice] button").getBoundingClientRect().right,
         [...document.querySelector(".topbar-in").children].find((item) => item.offsetWidth).getBoundingClientRect().left,
         document.querySelector("[data-site-notice] p").getBoundingClientRect().left]
      JS
      assert_operator close, :<=, width
      assert_in_delta bar, words, 1, "#{width} px: the words start where the bar does"
    end
  ensure
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end

  private

  def create_strip
    Announcement.create!(place: "top", audience: "everyone", kind: "warn", body_en: "The site will be down today.",
                         starts_at: 1.minute.ago, ends_at: 1.hour.from_now)
  end
end
