# frozen_string_literal: true

require "test_helper"
require_relative "../../support/no_internet_event"

# While a computer runs the event without internet nobody else changes it. Every address that could is tried, so a new
# one is tried too.
class NoInternetRefusalsWhileHeldTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
  include NoInternetEvent
  include StreamKitTestHelper

  ROWS = [Event, Round, Pod, Seating, Result, EventParticipant, Infraction, JudgeCall, JudgeCallMute, JudgeMark,
          JudgeNote, DeckCheck, EventStaff, EventInvitation, EventMessage, Notification].freeze

  setup do
    @event = running_event
    @round = @event.rounds.first
    @pod = @round.pods.order(:number).first
    @player = @pod.event_participants.first
    @player.player.user.update!(password: "password123")
    NoInternet::Hold.take(@event, by: users(:organizer_user))
  end

  test "every change in Organizer mode is refused, with a sentence" do
    routes = writes { |path| path.start_with?("/organizer/tournaments/:") }

    assert_operator routes.size, :>=, 35
    sign_in(users(:organizer_user))
    assert_nothing_changes(routes, "no_internet.held.staff")
  end

  test "the same for a judge" do
    sign_in(staff_member(@event, "judge"))
    assert_nothing_changes(writes { |path| path.start_with?("/organizer/tournaments/:") }, "no_internet.held.staff")
  end

  test "somebody who is not of the staff is told nothing about it" do
    User.create!(name: "Rival", email_address: "rival@example.com", password: "password123").tap do |user|
      EventOrganizer.create!(user: user)
      sign_in(user)
    end
    patch organizer_tournament_round_path(@event, @round), params: { round: { action: "publish" } }

    assert_equal I18n.t("flash.alert.not_allowed"), flash[:alert]
  end

  test "a player's report, confirmation, contest, drop and judge call are refused" do
    sign_in(@player.player.user)
    routes = writes { |path| path.start_with?("/t/:slug", "/tournaments/:tournament_id/event_participants") }

    assert_operator routes.size, :>=, 10
    assert_nothing_changes(routes, "no_internet.held.player")
  end

  test "a report goes through before and after, and the pages open all the while" do
    sign_in(@player.player.user)
    get play_me_path(@event.slug)
    assert_response :success
    get play_pairings_path(@event.slug)
    assert_response :success

    NoInternet::Hold.take_back(@event, by: users(:organizer_user))
    assert_difference(lambda {
      JudgeCall.count
    }, 1) { post play_judge_calls_path(@event.slug), params: { reason: "Judge!" } }
    assert_difference(-> { @round.results.count }, 4) do
      post play_pod_report_path(@event.slug, @pod), params: { type: "Win", winner_id: @player.id }
    end
  end

  test "Organizer mode's pages open" do
    sign_in(users(:organizer_user))
    [organizer_tournament_path(@event), organizer_tournament_round_path(@event, @round)].each do |path|
      get path
      assert_response :success
    end
  end

  # The dock runs the stream and never the tournament.
  test "whoever streams the event goes on, and changes nothing of it" do
    stream_kit
    dock_sign_in(users(:organizer_user))
    dock_send("event", id: @event.id)
    before = [fingerprint(@event), rows]
    dock_act("take", number: @pod.number)

    assert_response :success
    assert_equal "table", StreamKit::Stage.of(StreamKit::Kit.sole)["screen"]
    assert_equal before, [fingerprint(@event), rows]
  end

  test "another event of the same organizer is as ever" do
    other = running_event
    sign_in(users(:organizer_user))
    patch drop_organizer_tournament_event_participant_path(other, other.event_participants.first)

    assert_equal 1, other.event_participants.where(dropped: true).count
  end

  # The mark comes with the event itself.
  test "a player's page asks nothing more of the database, held or not" do
    sign_in(@player.player.user)
    held = queries { get play_me_path(@event.slug) }
    NoInternet::Hold.take_back(@event, by: users(:organizer_user))
    free = queries { get play_me_path(@event.slug) }

    assert_equal free.size, held.size
    assert_empty((held + free).grep(/no_internet_(holds|updates)/))
  end

  private

  def writes
    Rails.application.routes.routes.select do |route|
      route.verb.present? && route.verb != "GET" && route.defaults[:controller].present? && yield(route.path.spec.to_s)
    end
  end

  # The event's own, or of nothing at all where the address names something the event does not have.
  def address(route) # rubocop:disable Metrics/AbcSize
    id = { "organizer/rounds" => @round.id, "organizer/pods" => @pod.id, "organizer/event_participants" => @player.id,
           "event_participants" => @player.id }.fetch(route.defaults[:controller], SecureRandom.uuid)
    id = @event.id if route.path.spec.to_s.start_with?("/organizer/tournaments/:id")
    route.format({ id: id, tournament_id: @event.id, round_id: @round.id, pod_id: @pod.id, slug: @event.slug,
                   event_participant_id: @player.id }.slice(*route.required_parts))
  end

  def assert_nothing_changes(routes, sentence) # rubocop:disable Metrics/AbcSize
    before = rows
    routes.each do |route|
      process(route.verb.downcase.to_sym, address(route),
              params: { round: { action: "close" }, type: "Win", winner_id: @player.id, reason: "x" })
      assert_response :redirect, "#{route.verb} #{route.path.spec}"
      assert_equal I18n.t(sentence), flash[:alert], "#{route.verb} #{route.path.spec}"
    end
    assert_equal before, rows
  end

  def rows = ROWS.map { |model| [model.name, model.unscoped.count, model.unscoped.maximum(:updated_at)] }

  def queries(&block)
    list = []
    ActiveSupport::Notifications.subscribed(lambda { |*, payload|
      list << payload[:sql] unless payload[:name] == "SCHEMA"
    }, "sql.active_record", &block)
    list
  end
end
