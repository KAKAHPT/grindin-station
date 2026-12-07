# frozen_string_literal: true

require "test_helper"

# Owner, 2026-12-07: the organizer page has the Grid · List switch of /events over its events. ?view= picks it and is
# remembered in the same cookie as /events, so one choice serves both pages.
class OrganizerPageViewTest < ActionDispatch::IntegrationTest
  setup do
    @user = User.create!(name: "Porto Grinders", email_address: "view-#{SecureRandom.hex(3)}@example.com",
                         password: "password123", handle: "porto-view-org")
    @event = TournamentBuilder.build(players: 2, organizer: EventOrganizer.create!(user: @user),
                                     state: :registration_open)
  end

  test "the page shows tickets by default and the switch with Grid on" do
    get organizer_profile_path("porto-view-org")

    assert_select "[data-view-switch] a[aria-pressed=true]", text: "Grid"
    assert_select "[data-view-switch] a[href=?]", organizer_profile_path("porto-view-org", view: "list"), text: "List"
    assert_select "[data-event-list]", count: 0
    assert_select ".lp-evl"
  end

  test "?view=list lists the events in rows and is remembered, also for /events" do
    get organizer_profile_path("porto-view-org", view: "list")

    assert_select "[data-view-switch] a[aria-pressed=true]", text: "List"
    # The rows are for computers; phones keep their short list (both drawn, the screen width shows one).
    assert_select ".max-sm\\:hidden [data-event-list] [data-event-row]", minimum: 1
    assert_select ".sm\\:hidden [data-event-phone-list]", minimum: 1

    get organizer_profile_path("porto-view-org")
    assert_select "[data-event-list]"
    get events_path
    assert_select "[data-view-switch] a[aria-pressed=true]", text: "List"
  end

  # Owner, 2026-12-07 (computers; the fold is CSS, phones keep them open): the past events stay folded away behind
  # a "Past events (N)" button; a later page of them (the pager inside) opens with them unfolded.
  test "past events are folded behind a button that shows how many there are" do
    past = TournamentBuilder.build(players: 2, organizer: @event.event_organizer, state: :finished)
    past.update_columns(start_time: 10.days.ago, end_time: 9.days.ago) # rubocop:disable Rails/SkipsModelValidations

    get organizer_profile_path("porto-view-org")
    assert_select "[data-organizer-past] input#organizer_past:not([checked])"
    assert_select "[data-organizer-past] label[for=organizer_past]", text: "Past events (1)"
    assert_select "[data-organizer-past] .org-past-events [data-ticket-grid]"

    get organizer_profile_path("porto-view-org", page: 1)
    assert_select "[data-organizer-past] input#organizer_past[checked]"
  end

  test "without past events there is no button" do
    get organizer_profile_path("porto-view-org")
    assert_select "[data-organizer-past]", count: 0
  end
end
