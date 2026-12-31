# frozen_string_literal: true

require "application_system_test_case"

# The proxy questions open with their switch, the preview beside the form follows, and any policy fits a phone.
class EventProxiesSystemTest < ApplicationSystemTestCase
  FIELDS = "[data-proxy-fields]"

  setup do
    organizer = event_organizers(:standard_organizer)
    @event = TournamentBuilder.build(players: 4, organizer: organizer, state: :registration_open)
    @league = LeagueBuilder.build(players: 4, organizer: organizer, state: :registration_open)
  end

  test "the questions open with the switch, the preview follows, and it is saved" do
    page.current_window.resize_to(1440, 900)
    sign_in_as(users(:organizer_user))
    visit edit_organizer_tournament_path(@event)
    assert_no_field "tournament[proxy_policy]"
    find("#{FIELDS} .switch").click
    within(FIELDS) { find("span", text: "Partial", exact_text: true).click }
    fill_in "tournament[proxy_policy]", with: "Ten cards"
    within_frame(find("iframe")) { assert_selector "[data-event-proxies]", text: /Some proxies allowed\s+Ten cards/ }
    find("[data-modal-card] button[type=submit], [data-event-form] [type=submit]", match: :first).click
    assert_selector "[role=status], #notices [data-flash]"
    assert_equal [true, "partial", "Ten cards"], @event.reload.values_at(:proxy_friendly, :proxies, :proxy_policy)
  end

  test "the form and the page fit a phone in the three languages" do
    words = "Uma carta de cada vez, sempre a cores e legível. " * 5
    policy = "#{words}https://example.com/#{'politica-de-proxies-' * 5}"
    [@event, @league].each { |event| event.update!(proxy_friendly: true, proxies: "partial", proxy_policy: policy) }
    use_phone_viewport(width: 360, height: 740)
    sign_in_as(users(:organizer_user))
    %w[en pt es].each do |locale|
      visit edit_organizer_tournament_path(@event, locale: locale)
      assert_fits FIELDS
      visit organizer_league_path(@league, tab: "edit", locale: locale)
      assert_fits FIELDS
      visit play_event_path(@event.slug, locale: locale)
      assert_fits "[data-about]"
      visit league_path(@league.slug, locale: locale)
      assert_fits "[data-about]"
    end
  end

  private

  def assert_fits(box)
    assert_selector box
    wide = page.evaluate_script(<<~JS, box)
      (() => { const box = document.querySelector(arguments[0]), end = box.getBoundingClientRect().right + 0.5;
        return [...box.querySelectorAll("*")].filter((e) => e.getBoundingClientRect().right > end || e.scrollWidth > e.clientWidth + 1 && e.matches("dd, dd p")).length; })()
    JS
    assert_equal 0, wide, "#{box} at #{page.current_path}"
  end
end
