# frozen_string_literal: true

require "test_helper"
require_relative "../../support/no_internet_event"

# The internet is back: the computer sends what was played, the site checks it, a person answers, the site has it.
class NoInternetUpdatesControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
  include ActiveJob::TestHelper
  include NoInternetEvent
  include RateLimitStore

  Update = NoInternet::Update

  setup do
    @event = running_event
    @owner = users(:organizer_user)
    sign_in(@owner)
  end

  teardown { Features.settings = nil }

  test "checked first, then brought to the site when the person says so, in silence" do
    body = played_without_internet(@event)
    NoInternet::Hold.take(@event, by: @owner, laptop: body["log"]["laptop"])
    send_body(body)

    assert_response :accepted
    assert_equal ["checking", true, []], [answer["state"], answer["working"], answer["choices"]]
    before = fingerprint(@event)
    work

    assert_equal ["ready", %w[apply]], follow.values_at("state", "choices")
    assert_equal body["log"]["actions"].size, answer["report"]["left"]
    assert_operator answer["report"]["tables"], :>=, 5
    assert_equal before, fingerprint(@event), "looking wrote something"

    notices = Notification.count
    press("apply")
    clear_enqueued_jobs
    work { perform_enqueued_jobs(only: NoInternet::UpdateJob) }

    assert_equal ["done", []], follow.values_at("state", "choices")
    assert_equal body["log"]["end"], fingerprint(@event)
    assert_not_predicate @event.reload, :no_internet_held?
    assert_not_predicate @event, :finished?
    assert_equal notices, Notification.count
    assert_equal({ "actions" => body["log"]["actions"].size, "as_played" => false },
                 AuditEvent.find_by!(action: "updated_from_emergency").data)
    assert_equal @owner, AuditEvent.where(action: "round_closed", event: @event).first.actor_user
  end

  test "one refresh of the pages, for the round the site is at" do
    done(played_without_internet(@event)) do
      clear_enqueued_jobs
      NoInternet::UpdateJob.perform_now(Update.sole)
    end

    # The others are the Judge Center's, one for each language.
    pages, rest = enqueued_jobs.partition { |job| job["job_class"].start_with?("Live::") }

    assert_equal ["Live::BroadcastRoundJob"], pages.pluck("job_class")
    assert_equal @event.rounds.order(:number).last.to_global_id.to_s,
                 pages.sole["arguments"].first["_aj_globalid"]
    assert_equal ["Turbo::Streams::BroadcastStreamJob"] * I18n.available_locales.size, rest.pluck("job_class")
  end

  test "the same thing sent twice, and a longer version later, double nothing" do
    computer = NoInternetComputer.new(@event, seed: 4)
    half = computer.play(limit: 12).body
    whole = computer.play.body
    computer.off!
    done(half)
    counts = -> { [Round, Pod, Seating, Result, AuditEvent].map(&:count) }
    before = counts.call
    send_body(half)

    assert_equal "done", answer["state"]
    assert_no_enqueued_jobs(only: NoInternet::UpdateJob)
    assert_equal before, counts.call

    done(whole)

    assert_equal 12, answer["report"]["position"]
    assert_equal whole["log"]["end"], fingerprint(@event)
    assert_equal 2, Update.count
    # The first version again, from a second computer that never heard the answer.
    send_body(half)

    assert_equal "done", answer["state"]
  end

  test "changed on the site meanwhile: shown in names, and this computer's version is taken whole" do
    body = played_without_internet(@event, seed: 2)
    dropped = @event.event_participants.order(:id).first
    Registrations::Drop.call(participant: dropped, by: @owner)
    send_and_check(body)

    assert_equal ["changed", %w[use_this_computer keep_site]], answer.values_at("state", "choices")
    assert_includes answer["report"]["differences"], { "kind" => "only_computer", "round" => 2 }
    before = NoInternet::Snapshot.build(@event)["participants"]
    press("use_this_computer")
    work

    assert_equal "done", follow["state"]
    assert_equal body["log"]["end"], fingerprint(@event)
    assert_equal before, Update.sole.site_before["participants"]
    assert_equal true, AuditEvent.find_by!(action: "updated_from_emergency").data["as_played"]
    assert_equal %w[manual],
                 Seating.joins(pod: :round).where(rounds: { event_id: @event.id,
                                                            number: 2 }).distinct.pluck(:assigned_by)
  end

  test "or the site's is kept: nothing is written, the event is free, and the person can still change their mind" do
    body = played_without_internet(@event, seed: 2)
    NoInternet::Hold.take(@event, by: @owner, laptop: body["log"]["laptop"])
    Registrations::Drop.call(participant: @event.event_participants.order(:id).first, by: @owner)
    before = fingerprint(@event)
    send_and_check(body)
    press("keep_site")

    assert_equal ["kept_site", []], answer.values_at("state", "choices")
    assert_equal before, fingerprint(@event)
    assert_not_predicate @event.reload, :no_internet_held?
    send_and_check(body)

    assert_equal "changed", answer["state"]
  end

  test "the site moves on after the person chose: they are shown it again" do
    body = played_without_internet(@event, seed: 2)
    first, second = @event.event_participants.order(:id).first(2)
    Registrations::Drop.call(participant: first, by: @owner)
    send_and_check(body)
    press("use_this_computer")
    Registrations::Drop.call(participant: second, by: @owner)
    before = fingerprint(@event)
    work

    assert_equal "changed", follow["state"]
    assert_equal before, fingerprint(@event)
  end

  # With the first press and until it is over, not a moment longer: nobody asked for the event.
  test "nobody has the event: it is held while it is written, and free again when nothing was" do
    body = played_without_internet(@event, seed: 2)
    first, second = @event.event_participants.order(:id).first(2)
    send_and_check(body)
    assert_not_predicate @event.reload, :no_internet_held?
    press("apply")

    assert_equal body["log"]["laptop"], NoInternet::Hold.standing.sole.laptop
    Registrations::Drop.call(participant: first, by: @owner)
    work

    assert_equal "changed", follow["state"]
    assert_not_predicate @event.reload, :no_internet_held?
    press("use_this_computer")
    Registrations::Drop.call(participant: second, by: @owner)
    work

    assert_equal "changed", follow["state"]
    assert_not_predicate @event.reload, :no_internet_held?
    press("use_this_computer")
    Update.sole.tap { |update| update.log["base"] = "damaged" }.save!
    assert_error_reported(NoInternet::Shape::Invalid) { work }

    assert_equal "failed", follow["state"]
    assert_not_predicate @event.reload, :no_internet_held?
  end

  test "a hold the computer or a phone had is not let go when nothing could be written" do
    body = played_without_internet(@event, seed: 2)
    first, second = @event.event_participants.order(:id).first(2)
    [body["log"]["laptop"], nil].zip([first, second]).each do |laptop, dropped|
      hold = NoInternet::Hold.take(@event.reload, by: @owner, laptop: laptop)
      choice = send_and_check(body)["choices"].first
      press(choice)
      Registrations::Drop.call(participant: dropped, by: @owner)
      work

      assert_equal "changed", follow["state"]
      assert_equal hold, NoInternet::Hold.standing.sole
      NoInternet::Hold.take_back(@event, by: @owner)
    end
  end

  test "the internet goes a second time and a phone says so: the old list, sent once more, does not end that" do
    body = played_without_internet(@event)
    done(body)
    again = body.deep_dup.tap { |copy| copy["log"]["log_id"] = SecureRandom.uuid }
    send_and_check(again)
    phone = NoInternet::Hold.take(@event.reload, by: @owner)
    send_body(body)

    assert_equal ["done", phone], [answer["state"], NoInternet::Hold.standing.sole]
    send_and_check(again)

    assert_equal ["up_to_date", phone], [answer["state"], NoInternet::Hold.standing.sole]
  end

  test "over on the site: only the site's version can be kept" do
    body = played_without_internet(@event, seed: 2)
    @event.update_columns(state: Tournament.states[:finished]) # rubocop:disable Rails/SkipsModelValidations
    send_and_check(body)

    assert_equal ["changed", %w[keep_site], "finished"],
                 [answer["state"], answer["choices"], answer["report"]["blocked"]]
    press("use_this_computer")

    assert_response :conflict
    assert_equal "not_now", answer["error"]
  end

  test "a job lost half way is queued again by the page that follows it" do
    body = played_without_internet(@event)
    send_body(body)
    clear_enqueued_jobs
    follow

    assert_no_enqueued_jobs
    travel 1.minute do
      assert_enqueued_jobs(1, only: NoInternet::UpdateJob) { 2.times { follow } }
      work

      assert_equal "ready", follow["state"]
    end
  end

  test "a fault of ours writes nothing and can be tried again" do
    body = played_without_internet(@event)
    send_and_check(body)
    before = fingerprint(@event)
    press("apply")
    NoInternet::Update.sole.tap { |update| update.log["base"] = "damaged" }.save!
    assert_error_reported(NoInternet::Shape::Invalid) { work }

    assert_equal ["failed", %w[check keep_site]], follow.values_at("state", "choices")
    assert_equal before, fingerprint(@event)
    NoInternet::Update.sole.tap { |update| update.log["base"] = body["log"]["base"] }.save!
    press("check")
    work

    assert_equal "ready", follow["state"]
  end

  test "two jobs of the same update write once" do
    body = played_without_internet(@event)
    send_and_check(body)
    press("apply")
    twins = Array.new(2) { Update.sole }
    twins.each { |update| NoInternet::UpdateJob.perform_now(update) }

    assert_equal "done", follow["state"]
    assert_equal 1, AuditEvent.where(action: "updated_from_emergency").count
  end

  test "nothing to bring: the event is free again, for a judge too, and it is written down" do
    sign_in(judge = staff_member(@event, "judge"))
    body = played_without_internet(@event, limit: 0)
    NoInternet::Hold.take(@event, by: judge, laptop: body["log"]["laptop"])
    clear_enqueued_jobs
    send_and_check(body)

    assert_equal ["up_to_date", []], answer.values_at("state", "choices")
    assert_not_predicate @event.reload, :no_internet_held?
    hold = NoInternet::Hold.sole

    assert_equal ["updated", judge], [hold.release_reason, hold.released_by]
    assert_equal({ "actions" => 0, "as_played" => false },
                 AuditEvent.find_by!(action: "updated_from_emergency").data)
    assert_equal 1, enqueued_jobs.pluck("job_class").count("Live::BroadcastRoundJob")
    send_and_check(body)

    assert_equal 1, AuditEvent.where(action: "updated_from_emergency").count, "written down again for nothing"
  end

  test "held again after the update: the same actions, in the same list or another, free the event" do
    body = played_without_internet(@event)
    done(body)
    again = body.deep_dup.tap { |copy| copy["log"]["log_id"] = SecureRandom.uuid }
    { body => "done", again => "up_to_date" }.each do |sent, state|
      NoInternet::Hold.take(@event.reload, by: @owner, laptop: body["log"]["laptop"])
      send_and_check(sent)

      assert_equal state, answer["state"]
      assert_not_predicate @event.reload, :no_internet_held?, state
    end
  end

  test "brought once and played on there: nothing is offered that would take the site back, and the event is free" do
    body = played_without_internet(@event, limit: 5)
    done(body)
    get no_internet_event_path(@event), as: :json

    assert_equal({ "log_id" => body["log"]["log_id"], "actions" => 5, "end" => body["log"]["end"] }, answer["brought"])
    play_on_the_site
    before = fingerprint(@event)
    NoInternet::Hold.take(@event.reload, by: @owner, laptop: body["log"]["laptop"])
    send_and_check(body)

    assert_equal ["further", [], true], [*answer.values_at("state", "choices"), answer["report"]["brought"]]
    assert_equal before, fingerprint(@event)
    assert_not_predicate @event.reload, :no_internet_held?
    %w[use_this_computer apply].each do |choice|
      press(choice)
      assert_response :conflict
    end
    @event.update_columns(state: Tournament.states[:finished]) # rubocop:disable Rails/SkipsModelValidations
    send_and_check(body)

    assert_equal "further", answer["state"]
  end

  test "had already without an update, and played on there: the same" do
    body = played_without_internet(@event, limit: 5, seed: 2)
    done(body)
    again = body.deep_dup.tap { |copy| copy["log"]["log_id"] = SecureRandom.uuid }
    send_and_check(again)

    assert_equal "up_to_date", answer["state"]
    play_on_the_site
    send_and_check(again)

    assert_equal "further", answer["state"]
  end

  test "brought once, and a round undone on the site: both are shown, and that the site is the newer one" do
    body = played_without_internet(@event)
    done(body)
    @event.rounds.order(:number).last.undo!
    Registrations::Drop.call(participant: @event.event_participants.enrolled.order(:id).first, by: @owner)
    send_and_check(body)

    assert_equal ["changed", %w[use_this_computer keep_site]], answer.values_at("state", "choices")
    assert answer["report"]["brought"]
    press("use_this_computer")
    work

    assert_equal "done", follow["state"]
    assert_equal body["log"]["end"], fingerprint(@event)
  end

  test "another computer has the event: this one is only compared, until the event is taken back" do
    body = played_without_internet(@event, seed: 2)
    NoInternet::Hold.take(@event, by: @owner, laptop: body["log"]["laptop"])
    NoInternet::Hold.take_back(@event, by: @owner)
    hold = NoInternet::Hold.take(@event, by: @owner, laptop: SecureRandom.uuid)
    send_and_check(body)

    assert_equal ["ready", [], hold.laptop], [*answer.values_at("state", "choices"), answer.dig("taken_by", "laptop")]
    before = fingerprint(@event)
    press("apply")

    assert_response :conflict
    assert_equal "taken", answer["error"]
    work

    assert_equal [before, hold], [fingerprint(@event), NoInternet::Hold.standing.sole]
    NoInternet::Hold.take_back(@event, by: @owner)

    assert_equal [%w[apply], nil], follow.values_at("choices", "taken_by")
    press("apply")
    work

    assert_equal body["log"]["end"], fingerprint(@event)
  end

  test "nor may it choose between two versions, or free the event of the other computer" do
    body = played_without_internet(@event, seed: 2)
    Registrations::Drop.call(participant: @event.event_participants.order(:id).first, by: @owner)
    hold = NoInternet::Hold.take(@event, by: @owner, laptop: SecureRandom.uuid)
    send_and_check(body)

    assert_equal ["changed", []], answer.values_at("state", "choices")
    %w[use_this_computer keep_site].each do |choice|
      press(choice)
      assert_response :conflict
      assert_equal "taken", answer["error"]
    end
    assert_equal hold, NoInternet::Hold.standing.sole
    # What the site has already is no reason to end the other's hold either.
    send_and_check(played_without_internet(@event, limit: 0))

    assert_equal "up_to_date", answer["state"]
    assert_equal hold, NoInternet::Hold.standing.sole
  end

  test "another computer takes the event between the answer and the work: nothing is written" do
    body = played_without_internet(@event, seed: 2)
    other = SecureRandom.uuid
    send_and_check(body)
    press("apply")
    taken_by(other)
    before = fingerprint(@event)
    work

    assert_equal ["ready", []], follow.values_at("state", "choices")
    NoInternet::Hold.take_back(@event, by: @owner)
    Registrations::Drop.call(participant: @event.event_participants.order(:id).first, by: @owner)
    send_and_check(body)
    press("use_this_computer")
    taken_by(other)
    changed = fingerprint(@event)
    work

    assert_not_equal before, changed
    assert_equal ["changed", []], follow.values_at("state", "choices")
    assert_equal changed, fingerprint(@event)
    assert_equal other, NoInternet::Hold.standing.sole.laptop
  end

  test "keeping the site's version is written down, with what was left out" do
    body = played_without_internet(@event, seed: 2)
    NoInternet::Hold.take(@event, by: @owner, laptop: body["log"]["laptop"])
    Registrations::Drop.call(participant: @event.event_participants.order(:id).first, by: @owner)
    send_and_check(body)
    2.times { press("keep_site") }
    line = AuditEvent.where(action: "emergency_site_kept").sole

    assert_equal [@owner, @event], [line.actor_user, line.event]
    assert_equal({ "actions" => body["log"]["actions"].size, "number" => 1 }, line.data)
  end

  test "an action the site cannot do, every time: both versions can still be chosen" do
    body = played_without_internet(@event, seed: 2)
    close = NoInternet::SiteActions.instance_method(:close)
    broken = -> { Result.insert_all!([Result.first.attributes]) } # rubocop:disable Rails/SkipsModelValidations
    [broken, -> { raise NoMethodError, "ours" }].each do |fault|
      NoInternet::SiteActions.define_method(:close) { fault.call }
      before = fingerprint(@event)
      assert_error_reported { send_and_check(body) }

      assert_equal ["different", %w[use_this_computer keep_site]], answer.values_at("state", "choices")
      assert_equal({ "kind" => "refused", "do" => "close", "round" => 1 }, answer["report"]["differences"].sole)
      assert_equal before, fingerprint(@event)
    end
    press("use_this_computer")
    work

    assert_equal "done", follow["state"]
    assert_equal body["log"]["end"], fingerprint(@event)
  ensure
    NoInternet::SiteActions.define_method(:close, close)
    NoInternet::SiteActions.send(:private, :close)
  end

  test "a table high up kept for a player does not keep the tournament out" do
    @event.event_participants.order(:id).first.update!(fixed_table: 2500)
    body = played_without_internet(@event)
    done(body)

    assert_equal body["log"]["end"], fingerprint(@event)
  end

  test "taken back and the module off: an earlier update is only looked at" do
    body = played_without_internet(@event)
    send_and_check(body)
    Features.settings = Features.launch
    before = fingerprint(@event)

    assert_equal ["ready", []], follow.values_at("state", "choices")
    %w[apply check keep_site].each do |name|
      press(name)
      assert_response :not_found
    end
    assert_equal before, fingerprint(@event)
  end

  test "one job at a time: a second one of the same update leaves at once" do
    body = played_without_internet(@event)
    send_body(body)
    update = Update.sole
    elsewhere = PG.connect(ActiveRecord::Base.connection.raw_connection.conninfo_hash.compact)
    elsewhere.exec("SELECT pg_advisory_lock(#{update.lock_number})")
    NoInternet::UpdateJob.perform_now(update)

    assert_equal "checking", update.reload.state
    elsewhere.close
    # The database takes a moment to see that the other one is gone.
    20.times { update.reload.state == "checking" ? NoInternet::UpdateJob.perform_now(update) && sleep(0.05) : break }

    assert_equal "ready", update.reload.state
  end

  test "a job that comes late does nothing over again" do
    send_body(played_without_internet(@event))
    late = Update.sole
    NoInternet::UpdateJob.perform_now(Update.sole)

    assert_equal "checking", late.state
    assert_no_changes(-> { Update.sole.attributes }) { NoInternet::UpdateJob.perform_now(late) }
  end

  test "a judge may; a scorekeeper, a player, another organizer and a visitor may not" do
    body = played_without_internet(@event)
    sign_in(staff_member(@event, "judge"))
    send_body(body)

    assert_response :accepted
    id = answer["id"]
    stranger =
      User.create!(name: "Rival", email_address: "rival@example.com", password: "password123").tap do |user|
        EventOrganizer.create!(user: user)
      end
    [staff_member(@event, "scorekeeper"), users(:player_one), stranger].each do |user|
      reset!
      sign_in(user)
      send_body(body)
      assert_response :not_found
      get no_internet_event_update_path(@event, id), as: :json
      assert_response :not_found
      patch no_internet_event_update_path(@event, id), params: { answer: "apply" }, as: :json
      assert_response :not_found
    end
    reset!
    send_body(body)

    assert_response :unauthorized
    assert_equal "sign_in", answer["error"]
  end

  test "one event never answers for another" do
    body = played_without_internet(@event)
    send_body(body)
    id = answer["id"]
    other = running_event
    send_body(body, to: other)

    assert_response :unprocessable_content
    get no_internet_event_update_path(other, id), as: :json

    assert_response :not_found
  end

  test "a player of another event in the log is not found, and nothing of theirs is said" do
    body = played_without_internet(@event)
    other = running_event.event_participants.first
    body["log"]["actions"].find { |action| action["do"] == "result" }["winner"] = other.id
    send_and_check(body)

    assert_equal "different", answer["state"]
    assert_equal "refused", answer["report"]["differences"].sole["kind"]
    assert_not_includes response.body, other.id
  end

  test "what is not a log is refused" do
    body = played_without_internet(@event)
    { "invalid" => [{}, [], body.merge("points" => 1), { "log" => body["log"] }, body.merge("played" => {}),
                    body.merge("log" => body["log"].merge("event_id" => SecureRandom.uuid))] }.each do |error, bodies|
      bodies.each do |bad|
        send_body(bad)
        assert_response :unprocessable_content
        assert_equal error, answer["error"]
      end
    end
    post no_internet_event_updates_path(@event), params: { log: "x" }, headers: { "Accept" => "application/json" }

    assert_response :unprocessable_content
    post no_internet_event_updates_path(@event), params: "x" * (NoInternet::UpdatesController::MAX_BYTES + 1),
                                                 headers: { "Accept" => "application/json",
                                                            "Content-Type" => "text/plain" }

    assert_response :content_too_large
    assert_equal 0, Update.count
  end

  test "the form token is asked for" do
    body = played_without_internet(@event)
    ActionController::Base.allow_forgery_protection = true
    send_body(body)

    assert_response :unprocessable_content
    assert_equal "form_token", answer["error"]
    get no_internet_event_path(@event), as: :json
    post no_internet_event_updates_path(@event), params: body, as: :json, headers: { "X-CSRF-Token" => answer["token"] }

    assert_response :accepted
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  test "sent too often is asked to wait" do
    with_memory_rate_limit_store do
      31.times { send_body({}) }
    end

    assert_response :too_many_requests
    assert_equal "try_later", answer["error"]
  end

  test "with the module off only a held event is still updated" do
    body = played_without_internet(@event)
    Features.settings = Features.launch
    send_body(body)

    assert_response :not_found
    Features.settings = nil
    NoInternet::Hold.take(@event, by: @owner, laptop: body["log"]["laptop"])
    Features.settings = Features.launch
    done(body)

    assert_equal body["log"]["end"], fingerprint(@event)
    assert_equal "done", follow["state"], "still followed when the event is free again"
  end

  test "the players' names in the logs are not in ours, and the logs go after a month" do
    body = played_without_internet(@event)
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)

    assert_equal "[FILTERED]", filter.filter(body)["played"]
    assert_equal "[FILTERED]", filter.filter(body)["log"]["actions"]

    done(body)
    travel(29.days) { assert_no_difference(-> { Update.count }) { NoInternet::TrimJob.perform_now } }
    travel(31.days) { assert_difference(-> { Update.count }, -1) { NoInternet::TrimJob.perform_now } }
  end

  private

  def send_body(body, to: @event) = post(no_internet_event_updates_path(to), params: body, as: :json)
  def answer = response.parsed_body

  def work
    block_given? ? NoInternet::UpdateJob.perform_now(Update.order(:created_at).last) : perform_enqueued_jobs(only: NoInternet::UpdateJob)
  end

  def follow
    get no_internet_event_update_path(@event, Update.order(:created_at).last), as: :json
    assert_response :success
    answer
  end

  def press(name)
    patch(no_internet_event_update_path(@event, Update.order(:created_at).last), params: { answer: name }, as: :json)
  end

  # An organizer takes the event back while it is held for the writing, and another computer takes it.
  def taken_by(laptop)
    assert_raises(NoInternet::Hold::Taken) { NoInternet::Hold.take(@event, by: @owner, laptop: laptop) }
    NoInternet::Hold.take_back(@event, by: @owner)
    NoInternet::Hold.take(@event, by: @owner, laptop: laptop)
  end

  def send_and_check(body)
    send_body(body)
    work
    follow
  end

  # The round there is finished and closed by its own buttons, and the next one is published.
  def play_on_the_site # rubocop:disable Metrics/AbcSize
    round = @event.rounds.order(:number).last
    press_round(round, "publish") unless round.published
    press_round(round, "start") unless round.reload.started_at
    round.pods.each { |pod| Results::Apply.call(pod: pod, type: "Win", winner: pod.event_participants.first, by: @owner) }
    press_round(round, "close")
    press_round(@event.rounds.order(:number).last, "publish")

    assert_operator @event.rounds.maximum(:number), :>, round.number
  end

  def press_round(round, action)
    patch organizer_tournament_round_path(@event, round), params: { round: { action: action } }
  end

  def done(body)
    assert_equal "ready", send_and_check(body)["state"]
    press("apply")
    block_given? ? yield : work
    assert_equal "done", follow["state"]
  end
end
