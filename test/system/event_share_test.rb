# frozen_string_literal: true

require "application_system_test_case"

# A share button on every event ticket (events, my events) and in the event page's header (owner, 2026-12-05): it
# opens the phone's own share sheet with the event's link; where the browser has none it copies the link.
class EventShareTest < ApplicationSystemTestCase
  setup do
    @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                          state: :registration_open)
    @tournament.update!(start_time: 6.days.from_now, end_time: 6.days.from_now + 8.hours)
    use_phone_viewport
  end

  test "the ticket's share button opens the share sheet with the event's link" do
    visit events_path
    stub_share
    ticket = find("article.lp-evr[data-upcoming-event='#{@tournament.slug}']")
    ticket.find(".lp-evr-cov [data-share-button]").click

    shared = page.evaluate_script("window.__shared")
    assert_equal @tournament.name, shared["title"]
    assert_match %r{\Ahttps?://}, shared["url"], "a full link"
    assert_equal play_event_path(@tournament.slug), URI(shared["url"]).path
    assert_current_path events_path, ignore_query: true
  end

  test "the event page's header has the share button; without a share sheet it copies the link" do
    visit play_event_path(@tournament.slug)
    page.execute_script(<<~JS)
      Object.defineProperty(navigator, "share", { value: undefined, configurable: true });
      Object.defineProperty(navigator, "clipboard", { value: { writeText: async (t) => { window.__copied = t; } },
                                                      configurable: true });
    JS
    find("[data-event-header] [data-share-button]").click

    assert_selector "[data-event-header] [data-share-button][data-copied]"
    assert_equal play_event_path(@tournament.slug), URI(page.evaluate_script("window.__copied")).path
  end

  private

  def stub_share
    page.execute_script(<<~JS)
      Object.defineProperty(navigator, "share", { value: async (data) => { window.__shared = data; }, configurable: true });
    JS
  end
end
