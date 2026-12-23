# frozen_string_literal: true

require "application_system_test_case"

# A share button on every event ticket (events, my events) and in the event page's header (owner, 2026-12-05). Since
# 2026-12-11 (owner) it opens a dialog with a large QR code of the event's link, for a phone's camera, and under it
# Share… (the phone's own share sheet) and Copy link.
class EventShareTest < ApplicationSystemTestCase
  setup do
    @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                          state: :registration_open)
    @tournament.update!(start_time: 6.days.from_now, end_time: 6.days.from_now + 8.hours)
    use_phone_viewport
  end

  test "the ticket's share button opens the QR code; Share… opens the share sheet with the event's link" do
    visit events_path
    stub_share
    ticket = find("article.lp-evr[data-upcoming-event='#{@tournament.slug}']", match: :first)
    ticket.find(".lp-evr-cov [data-share-button]").click

    within "dialog[data-share-dialog][open]" do
      assert_text @tournament.name
      qr = find("img[data-share-qr]")
      assert_equal play_event_path(@tournament.slug), Rack::Utils.parse_query(URI(qr[:src]).query)["path"]
      assert page.evaluate_script("document.querySelector('img[data-share-qr]').naturalWidth").positive?, "drawn"
      find("[data-share-native]").click
    end

    shared = page.evaluate_script("window.__shared")
    assert_equal @tournament.name, shared["title"]
    assert_match %r{\Ahttps?://}, shared["url"], "a full link"
    assert_equal play_event_path(@tournament.slug), URI(shared["url"]).path
    assert_current_path events_path, ignore_query: true
  end

  test "the event page's header has the share button; Copy link copies the link and the dialog closes" do
    visit play_event_path(@tournament.slug)
    page.execute_script(<<~JS)
      Object.defineProperty(navigator, "share", { value: undefined, configurable: true });
      Object.defineProperty(navigator, "clipboard", { value: { writeText: async (t) => { window.__copied = t; } },
                                                      configurable: true });
    JS
    find("[data-event-header] [data-share-button]").click

    within "dialog[data-share-dialog][open]" do
      assert_no_selector "[data-share-native]", visible: :visible
      find("[data-share-copy]").click
      assert_selector "[data-share-copy][data-copied]"
    end
    assert_equal play_event_path(@tournament.slug), URI(page.evaluate_script("window.__copied")).path
    find("dialog[data-share-dialog][open] [data-share-close]").click
    assert_no_selector "dialog[data-share-dialog][open]"
  end

  test "Share table on My table opens the QR of the pairings at that table" do
    round = @tournament.rounds.create!(type: SwissRound, number: 1)
    round.update!(published: true, started_at: Time.current)
    pod = round.pods.order(:number).first
    user = pod.event_participants.first.player.user
    user.update!(password: "password123")
    sign_in_as user
    visit play_me_path(@tournament.slug)
    find("[data-table-share] [data-share-button]").click

    within "dialog[data-share-dialog][open]" do
      path = Rack::Utils.parse_query(URI(find("img[data-share-qr]")[:src]).query)["path"]
      assert_equal play_pairings_path(@tournament.slug, round: 1, anchor: "pod_#{pod.id}"), path
    end
  end

  # It followed the title, so it moved with the title's length from page to page (owner, 2026-12-06); in the top-right
  # corner without a circle, as on a ticket, since 2026-12-23.
  test "the header's share button stays in the header's top-right corner on every page of the event" do
    league = League.create!(name: "A league with quite a long name to wrap", state: :registration_open,
                            event_organizer: event_organizers(:standard_organizer),
                            start_time: 1.day.from_now, end_time: 30.days.from_now)
    paths = [play_event_path(@tournament.slug), play_standings_path(@tournament.slug), league_path(league)]
    offsets =
      paths.map do |path|
        visit path
        assert_selector "[data-event-header] > [data-share-button]"
        page.evaluate_script(<<~JS)
          (() => {
            const head = document.querySelector("[data-event-header]").getBoundingClientRect();
            const button = document.querySelector("[data-event-header] [data-share-button]").getBoundingClientRect();
            return [Math.round(head.right - button.right), Math.round(button.top - head.top)];
          })()
        JS
      end

    assert_equal 1, offsets.uniq.size, "the same place on every page: #{offsets.inspect}"
    assert_operator offsets.first.max, :<=, 20
    circle = "getComputedStyle(document.querySelector('[data-event-header] [data-share-button]')).borderTopWidth"
    assert_equal "0px", page.evaluate_script(circle)
  end

  private

  def stub_share
    page.execute_script(<<~JS)
      Object.defineProperty(navigator, "share", { value: async (data) => { window.__shared = data; }, configurable: true });
    JS
  end
end
