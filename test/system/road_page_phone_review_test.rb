# frozen_string_literal: true

require "application_system_test_case"

# Owner on a phone, 2026-12-21: the Road page's line under the title and a site admin's Take off the Road.
class RoadPagePhoneReviewTest < ApplicationSystemTestCase
  setup do
    upcoming = TournamentBuilder.build(players: 2, organizer: event_organizers(:standard_organizer),
                                       state: :registration_open)
    upcoming.update_columns(road_ticket_count: 3, start_time: 4.days.from_now, end_time: 4.days.from_now + 8.hours, # rubocop:disable Rails/SkipsModelValidations
                            country: "ES")
  end

  # Owner on a phone, 2026-12-21: the line under the title reads "Tickets available for the Euro", text alone, with no
  # gold box around it.
  test "the line under the title is plain text" do
    use_phone_viewport(width: 390)
    visit road_path
    sub = page.evaluate_script(<<~JS)
      (() => { const el = document.querySelector(".rd-sub"), s = getComputedStyle(el);
               return { text: el.textContent.trim(), background: s.backgroundColor, shadow: s.boxShadow,
                        icon: !!el.querySelector("svg") }; })()
    JS
    assert_equal "Tickets available for the Euro", sub["text"].gsub(/[[:space:]]+/, " ")
    assert_includes ["rgba(0, 0, 0, 0)", "transparent"], sub["background"]
    assert_equal "none", sub["shadow"]
    assert_not sub["icon"]
  end

  # Owner on a phone, 2026-12-21: the four figures (qualifier events, tickets, tickets given, players qualified) float
  # with no box, on a phone and on a computer.
  test "the four figures have no box" do
    [[390, 844], [1280, 900]].each do |width, height|
      page.driver.browser.manage.window.resize_to(width, height)
      visit road_path
      figures = page.evaluate_script(<<~JS)
        [...document.querySelectorAll("[data-road-figure]")].map((el) => {
          const s = getComputedStyle(el);
          return { background: s.backgroundColor, shadow: s.boxShadow, blur: s.backdropFilter };
        })
      JS
      assert_equal 4, figures.size
      figures.each do |figure|
        assert_includes ["rgba(0, 0, 0, 0)", "transparent"], figure["background"], width
        assert_equal "none", figure["shadow"], width
        assert_includes ["none", nil, ""], figure["blur"], width
      end
    end
  end

  # Owner on a phone, 2026-12-21: a site admin's Take off the Road had a red dot before the word; only the word now.
  test "Take off the Road has no dot" do
    use_phone_viewport(width: 390)
    sign_in_as(users(:admin_user))
    visit road_path
    dot = page.evaluate_script(
      "getComputedStyle(document.querySelector('[data-road-take-off]'), '::before').content"
    )
    assert_includes ["none", "normal"], dot
  end

  # Owner on a phone, 2026-12-21: Put back (a tournament taken off the Road) loses its green dot too.
  test "Put back has no dot" do
    off = TournamentBuilder.build(players: 2, organizer: event_organizers(:standard_organizer),
                                  state: :registration_open)
    off.update_columns(road_ticket_count: 2, road_excluded: true, start_time: 5.days.from_now, # rubocop:disable Rails/SkipsModelValidations
                       end_time: 5.days.from_now + 8.hours)
    use_phone_viewport(width: 390)
    sign_in_as(users(:admin_user))
    visit road_path
    dot = page.evaluate_script(
      "getComputedStyle(document.querySelector('[data-road-put-back]'), '::before').content"
    )
    assert_includes ["none", "normal"], dot
  end

  # A small phone held sideways, 2026-12-23: the four figures' labels printed over each other in pt and es.
  test "the figures' labels keep clear of each other on a phone held sideways" do
    [640, 667, 734].product(%w[pt es]).each do |width, locale|
      page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride",
                                      width: width, height: 360, deviceScaleFactor: 1, mobile: true)
      visit road_path(locale: locale)
      assert_selector ".rd-head .eu-figs"
      crossed = page.evaluate_script(<<~JS)
        (() => { const texts = [...document.querySelectorAll(".rd-head .eu-figs *")].flatMap((el) => [...el.childNodes]).filter((n) => n.nodeType === 3 && n.data.trim())
                   .map((n) => { const range = document.createRange(); range.selectNodeContents(n); return { word: n.data.trim(), box: range.getBoundingClientRect() }; });
                 return texts.flatMap((a, i) => texts.slice(i + 1).filter((b) => a.box.left < b.box.right && b.box.left < a.box.right && a.box.top + 3 < b.box.bottom && b.box.top + 3 < a.box.bottom)
                   .map((b) => `${a.word} / ${b.word}`)); })()
      JS
      assert_empty crossed, "#{width} (#{locale})"
    end
  ensure
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end
end
