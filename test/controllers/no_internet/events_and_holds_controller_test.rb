# frozen_string_literal: true

require "test_helper"
require_relative "../../support/no_internet_event"

# The copy a computer takes, the hold it asks for, and who may.
class NoInternetEventsAndHoldsControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
  include NoInternetEvent

  setup do
    @event = running_event
    @owner = users(:organizer_user)
    @laptop = SecureRandom.uuid
    sign_in(@owner)
  end

  teardown { Features.settings = nil }

  test "the copy, with what the computer needs to come back" do
    get no_internet_event_copy_path(@event), as: :json

    assert_response :success
    assert_equal "no-store", response.headers["Cache-Control"]
    assert_equal fingerprint(@event), answer["fingerprint"]
    assert_equal answer["fingerprint"], answer["copy"]["fingerprint"]
    assert_equal NoInternet::Bundle.digest, answer["engine"]
    assert_equal 8, answer["copy"]["participants"].size
    assert_predicate answer["token"], :present?
    assert_nil answer["hold"]
    assert_in_delta Time.current, Time.iso8601(answer["time"]), 5
    assert_not_includes response.body, "@example.com"
  end

  test "the rules are sent once and then only when they change" do
    2.times { get no_internet_bundle_path, as: :json } # the first one still carries "signed in"

    assert_response :success
    assert_equal NoInternet::Bundle.text, response.body
    get no_internet_bundle_path,
        headers: { "If-None-Match" => response.headers["ETag"], "Accept" => "application/json" }

    assert_response :not_modified
  end

  test "no copy of a league, a 1v1 or an event that is not being played" do
    @event.update_columns(state: Tournament.states[:finished]) # rubocop:disable Rails/SkipsModelValidations
    get no_internet_event_copy_path(@event), as: :json

    assert_response :unprocessable_content
    assert_equal "not_running", answer["error"]
    one_v_one = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                        format: "one_v_one")
    get no_internet_event_copy_path(one_v_one), as: :json

    assert_response :unprocessable_content
    league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    get no_internet_event_copy_path(league), as: :json

    assert_response :not_found
  end

  test "organizers and judges only; nobody else learns that the event is there" do
    paths = [no_internet_event_path(@event), no_internet_event_copy_path(@event)]
    sign_in(staff_member(@event, "judge"))
    paths.each { |path| get(path, as: :json) && assert_response(:success) }

    [staff_member(@event, "scorekeeper"), users(:player_one)].each do |user|
      reset!
      sign_in(user)
      paths.each { |path| get(path, as: :json) && assert_response(:not_found) }
      theirs = response.body
      get no_internet_event_path(SecureRandom.uuid), as: :json

      assert_equal theirs, response.body
      post no_internet_event_hold_path(@event), as: :json

      assert_response :not_found
    end
    reset!
    paths.each { |path| get(path, as: :json) && assert_response(:unauthorized) }
    get no_internet_event_path(@event)

    assert_redirected_to new_session_path
  end

  test "a computer takes the event; another one is told who has it" do
    hold(laptop: @laptop)

    assert_response :success
    assert_equal [@laptop, 1, @owner.name], answer["hold"].values_at("laptop", "number", "by")
    hold(laptop: SecureRandom.uuid)

    assert_response :conflict
    assert_equal ["taken", @laptop], [answer["error"], answer.dig("hold", "laptop")]
    hold(laptop: "not a code")

    assert_response :bad_request
  end

  test "a button on a phone, and the event taken back from it" do
    post no_internet_event_hold_path(@event), headers: { "Referer" => organizer_tournament_url(@event) }

    assert_redirected_to organizer_tournament_url(@event)
    assert_equal I18n.t("no_internet.notices.held"), flash[:notice]
    assert_predicate @event.reload, :no_internet_held?
    delete no_internet_event_hold_path(@event)

    assert_equal I18n.t("no_internet.notices.taken_back"), flash[:notice]
    assert_not_predicate @event.reload, :no_internet_held?
  end

  test "taken back by an organizer or a site admin, not by a judge; the computer hears of it" do
    hold(laptop: @laptop)
    sign_in(judge = staff_member(@event, "judge"))
    delete no_internet_event_hold_path(@event), as: :json

    assert_response :not_found
    judge.update_columns(admin: true) # rubocop:disable Rails/SkipsModelValidations
    delete no_internet_event_hold_path(@event), as: :json

    assert_response :success
    sign_in(@owner)
    hold(laptop: @laptop, number: 1)

    assert_response :conflict
    assert_equal "taken_back", answer["error"]
  end

  test "with the module off nothing answers, but for an event a computer holds" do
    addresses = [[:get, no_internet_bundle_path], [:get, no_internet_event_copy_path(@event)],
                 [:get, no_internet_event_path(@event)], [:post, no_internet_event_hold_path(@event)],
                 [:delete, no_internet_event_hold_path(@event)], [:post, no_internet_event_updates_path(@event)]]
    Features.settings = Features.launch
    addresses.each { |verb, path| process(verb, path, as: :json) && assert_response(:not_found, path) }
    assert_equal 0, NoInternet::Hold.count

    Features.settings = nil
    hold(laptop: @laptop)
    Features.settings = Features.launch
    get no_internet_event_copy_path(@event), as: :json

    assert_response :not_found
    get no_internet_event_path(@event), as: :json

    assert_equal [false, 1], [answer["module_on"], answer.dig("hold", "number")]
    delete no_internet_event_hold_path(@event), as: :json

    assert_response :success
    hold(laptop: @laptop)

    assert_response :not_found
  end

  private

  def answer = response.parsed_body
  def hold(**params) = post(no_internet_event_hold_path(@event), params: params, as: :json)
end
