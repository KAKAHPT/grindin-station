# frozen_string_literal: true

require "test_helper"

# Featured needs a site admin (owner, 2026-12-11): the organizer's tick is a request; the event joins the Featured
# strip only once an admin approves it.
class FeaturedApprovalTest < ActionDispatch::IntegrationTest
  setup do
    @organizer = users(:organizer_user)
    @admin = users(:admin_user)
    @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                          state: :registration_open)
  end

  def sign_in_as(user)
    delete session_path
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end

  def ask
    sign_in_as @organizer
    patch organizer_tournament_path(@tournament), params: { tournament: { featured_requested: "1" } }
  end

  test "the organizer's tick asks, it does not feature; the admins hear of it" do
    ask

    assert_redirected_to organizer_tournament_path(@tournament)
    assert_predicate @tournament.reload, :featured_requested?
    assert_not @tournament.featured?
    assert_equal 1, Notification.where(user: @admin, kind: "featured_requested", subject: @tournament).count
    assert_equal({ "requested" => true }, AuditEvent.where(action: "featured_requested").last.data)

    get events_path
    assert_select "[data-featured-event='#{@tournament.slug}']", count: 0
  end

  test "the organizer cannot feature the event by sending the old field" do
    sign_in_as @organizer
    patch organizer_tournament_path(@tournament), params: { tournament: { featured: "1", name: "Renamed" } }

    assert_not @tournament.reload.featured?
    assert_equal "Renamed", @tournament.name
  end

  test "Settings says where the request stands" do
    sign_in_as @organizer
    get edit_organizer_tournament_path(@tournament)
    assert_select "input[type=checkbox][name='tournament[featured_requested]']:not([checked])"
    assert_select "[data-featured-status]", count: 0

    ask
    get edit_organizer_tournament_path(@tournament)
    assert_select "[data-featured-status=waiting]"

    @tournament.update_columns(featured: true) # rubocop:disable Rails/SkipsModelValidations
    get edit_organizer_tournament_path(@tournament)
    assert_select "[data-featured-status=on]"
  end

  test "an admin approves: the event is featured and the organizer is told" do
    ask
    sign_in_as @admin

    get admin_events_path(featured: "requested")
    assert_select "tr[data-event='#{@tournament.id}'] [data-featured-requested]"
    assert_select "tr[data-event]", count: 1

    patch featured_admin_event_path(@tournament, to: "on")

    assert_predicate @tournament.reload, :featured?
    assert_equal 1, Notification.where(user: @organizer, kind: "featured_approved", subject: @tournament).count
    get events_path
    assert_select "[data-featured-event='#{@tournament.slug}']"
  end

  test "an admin declines: the request goes away and the organizer is told" do
    ask
    sign_in_as @admin

    patch featured_admin_event_path(@tournament, to: "off")

    assert_not @tournament.reload.featured?
    assert_not @tournament.featured_requested?
    assert_equal 1, Notification.where(user: @organizer, kind: "featured_declined", subject: @tournament).count
  end

  test "the organizer takes the event out of Featured alone, and asking again needs a new approval" do
    @tournament.update_columns(featured: true, featured_requested: true) # rubocop:disable Rails/SkipsModelValidations
    sign_in_as @organizer

    patch organizer_tournament_path(@tournament), params: { tournament: { featured_requested: "0" } }
    assert_not @tournament.reload.featured?

    patch organizer_tournament_path(@tournament), params: { tournament: { featured_requested: "1" } }
    assert_not @tournament.reload.featured?
    assert_predicate @tournament, :featured_requested?
  end

  test "saving other settings does not ask again or tell the admins twice" do
    ask
    patch organizer_tournament_path(@tournament), params: { tournament: { featured_requested: "1", name: "Again" } }

    assert_equal 1, Notification.where(kind: "featured_requested", subject: @tournament).count
  end

  test "the admin events page says how many requests wait" do
    ask
    sign_in_as @admin

    get admin_events_path
    assert_select "a[data-featured-waiting][href*='featured=requested']", text: /1/
  end

  test "a notice opens the right place" do
    ask
    sign_in_as @admin
    post open_notification_path(Notification.find_by!(user: @admin, kind: "featured_requested"))

    assert_redirected_to %r{/admin/events\?.*featured=requested}
  end
end
