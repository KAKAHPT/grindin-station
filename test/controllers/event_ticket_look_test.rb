# frozen_string_literal: true

require "test_helper"

# The event ticket, owner's option C1 (2026-12-13): the name and format line over the cover, the organizer and the
# state under it, then a clean foot: the city with the date under it, the players and the save button (the date only
# there, no chip on the cover). No View event, no Register: the whole ticket opens the event, where Register sits at
# the top.
class EventTicketLookTest < ActionDispatch::IntegrationTest
  setup do
    @event = events(:medium_tournament)
    @event.update!(address: "Rua Augusta 100, Lisboa", maximum_participants: 32)
  end

  test "a ticket has no View event or Register button and opens the event from anywhere" do
    get events_path

    page = play_event_path(@event.slug)
    within_ticket do
      assert_select "a", text: I18n.t("landing.upcoming.view"), count: 0
      assert_select "[data-register]", count: 0
      assert_select "a[data-ticket-hit][href=?][tabindex='-1'][aria-hidden=true]", page
      assert_select ".lp-evr-cov .lp-evr-ovl h3 a[href=?]", page, text: @event.name
      assert_select "[data-ticket-chip]", count: 0
    end
  end

  # One block under the cover (owner, 2026-12-13): organizer, city, date, then the players on the date's line; the save
  # mark is on the cover beside share since 2026-12-23.
  test "the foot holds the organizer, the city, the date, the players of the limit; save is on the cover" do
    get events_path

    within_ticket do
      assert_select "[data-ticket-foot] > .lp-evr-orgrow .lp-evr-org"
      assert_select "[data-ticket-foot] > [data-ticket-city][title=Lisboa]", text: "Lisboa"
      assert_select ".lp-evr-orgrow + [data-ticket-city] + [data-ticket-date] + [data-ticket-count]"
      assert_select "[data-ticket-foot] [data-ticket-date]", text: I18n.l(@event.start_time, format: "%a %-d %b")
      assert_select "[data-ticket-foot] [data-ticket-count]",
                    text: "#{@event.event_participants.enrolled.count}/32 registered"
      assert_select ".lp-evr-cov [data-save-event='#{@event.id}']"
      assert_select "[data-ticket-when], [data-ticket-excerpt]", count: 0
    end
  end

  test "without a player limit the count has no slash; a date to be announced says so" do
    @event.update!(maximum_participants: nil, date_tba: true)

    get events_path

    within_ticket do
      assert_select "[data-ticket-count]", text: "#{@event.event_participants.enrolled.count} registered"
      assert_select "[data-ticket-date]", text: I18n.t("play.events.date_tba")
    end
  end

  test "an open registration is named on the ticket, since no Register button says it any more" do
    get events_path

    within_ticket { assert_select "[data-state-line=registration_open]", text: "Registration open" }
  end

  test "a viewer already registered reads Registered on the ticket" do
    user = User.create!(name: "Ticket Reader", email_address: "ticket-reader@example.com", password: "password123")
    Registrations::Enroll.call(event: @event, player: user.player)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }

    get events_path

    # When check-in opens, while it is still to come (owner, 2026-12-21); Registered without a self check-in.
    within_ticket { assert_select ".lp-evr-orgrow [data-state-line=check_in]", text: /Check-in opens/ }
    @event.update!(self_check_in_enabled: false)
    get events_path
    within_ticket { assert_select ".lp-evr-orgrow [data-registered]", text: /Registered/ }
  end

  # Owner, 2026-12-24: every ticket of a Past list read Finished, or Registered for who had played. A finished event
  # says neither; one left open past its date still reads Registration closed, to its players too.
  test "a finished event says neither Finished nor Registered; one left open past its date reads Registration closed" do
    user = User.create!(name: "Past Reader", email_address: "past-reader@example.com", password: "password123")
    @event.event_participants.create!(player: user.player, accepted_terms: true)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    past = { start_time: 3.days.ago, end_time: 2.days.ago }

    views = %w[grid list]
    { "finished" => nil, "registration_open" => "Registration closed" }.each do |state, text|
      @event.update_columns(state: Tournament.states[state], **past) # rubocop:disable Rails/SkipsModelValidations
      views.each do |view|
        get events_path(filter: "past", view: view)
        within_ticket do
          assert_select "[data-registered]", count: 0
          assert_select "[data-state-line]", { count: text ? 1 : 0 }.merge(text ? { text: text } : {})
        end
      end
    end
  end

  # Owner, 2026-12-24: the registration first, then the organizer (the other way round since 2026-12-13), both before
  # the description.
  test "the event page puts the registration card, then the organizer, before the description" do
    get play_event_path(@event.slug)

    html = response.body
    assert_operator html.index("<section data-registration"), :<, html.index("data-event-organizer-card"),
                    "the registration card comes first"
    assert_operator html.index("data-event-organizer-card"), :<, html.index("<section data-about"),
                    "the organizer comes before the description"
  end

  private

  def within_ticket(&block)
    assert_select("[data-upcoming-event=?]", @event.slug, &block)
  end
end
