# frozen_string_literal: true

require "application_system_test_case"
require_relative "../support/no_internet_update_page"

# "Update the tournament online" in a real browser and against the real addresses: checked first, then written when the
# person says so; every way it can go wrong says what to do, in words, and loses nothing.
class NoInternetUpdateTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength
  include NoInternetUpdatePage

  setup do
    @event = running_event
    @owner = users(:organizer_user)
    sign_in_as(@owner)
  end

  teardown { Features.settings = nil }

  test "checks first, updates when told to, and leaves the last round to be closed on the site" do
    computer = played_here(@event)
    NoInternet::Hold.take(@event, by: @owner, laptop: laptop(computer))
    open_update(computer, held: true)
    see("checking")
    before = fingerprint(@event)
    see_after_work("ready")

    assert_text(/Everything matches\. Ready to update the site\.\s+\d+ rounds, \d+ tables(, \d+ drops?)?\./)
    assert_equal before, fingerprint(@event), "looking wrote something"
    click_button "Update now"
    see("updating")
    see_after_work("done")

    assert_text "Done. On the site: Finals."
    assert_text "Close the last round on the site to finish the tournament."
    assert_equal computer[:body]["log"]["end"], fingerprint(@event)
    assert_empty outcomes
    round = window_opened_by { click_link "Open the round on the site" }
    within_window(round) do
      assert_current_path organizer_tournament_round_path(@event, @event.rounds.order(:number).last)
    end

    assert_equal ["updated"], outcomes
  end

  test "what was played leaves this computer when the site has it, and the event is not held again" do
    computer = played_here(@event)
    open_update(computer)
    see_after_work("ready")
    page.execute_script(<<~JS)
      const asking = window.fetch
      const gate = new Promise((resolve) => { window.openGate = resolve })
      window.fetch = async (address, options) => {
        if (address.endsWith(parcel.log.event_id)) await gate
        return asking(address, options)
      }
    JS
    click_button "Update now"
    see_after_work("done")

    assert(eventually { page.evaluate_script("window.kept === null") })
    # The page told the site that it runs the event in the very second the update was brought.
    NoInternet::Hold.take(@event.reload, by: @owner, laptop: laptop(computer))
    page.execute_script("window.openGate()")

    assert(eventually { !@event.reload.no_internet_held? })
    page.execute_script("window.stop(); window.mount()")
    see("nothing")

    assert_link "Open the event on the site", href: organizer_tournament_rounds_path(@event)
  end

  test "sent again it has everything already, and says when the site has moved on, with nothing to choose" do
    computer = played_here(@event)
    updated(computer)
    again
    see("done")

    assert_text "Done. On the site: Finals."
    NoInternet::Update.delete_all # another computer with the same file
    again
    see_after_work("up_to_date")

    assert_text "The site already has everything. On the site: Finals."
    @event.reload.update_columns(state: Tournament.states[:finished]) # rubocop:disable Rails/SkipsModelValidations
    again
    see_after_work("further")

    assert_text "The site already has everything played here, and has moved on."
    assert_no_text "the site is the newer of the two"
    assert_no_button "Use this computer"
    assert_no_button "Keep the site"
    assert(eventually { page.evaluate_script("window.kept === null") })
  end

  test "a round undone on the site after the update: both are shown, and which one is newer" do
    computer = played_here(@event)
    updated(computer)
    @event.rounds.order(:number).last.undo!
    Registrations::Drop.call(participant: @event.event_participants.enrolled.order(:id).first, by: @owner)
    again
    see_after_work("changed")

    assert_text "The site had all of this once, and was changed there since: the site is the newer of the two."
    assert_button "Use this computer"
  end

  test "emergency mode off on the site and nobody holding the event: said so, and what the site has it still says" do
    computer = played_here(@event)
    open_update(computer)
    page.execute_script("window.stop()")
    Features.settings = Features.settings.merge(no_internet: false)
    NoInternet::Update.delete_all # not even its address is there
    page.execute_script("window.mount()")
    see("switched_off")

    assert_text "ask for it to be switched on again"
    Features.settings = nil
    click_button "Check again"
    see_after_work("ready")
    click_button "Update now"
    see_after_work("done")
    page.execute_script("window.stop()")
    Features.settings = Features.settings.merge(no_internet: false)
    again
    see("done")
  end

  test "changed on the site: side by side in names, and the choice says what the site loses" do
    computer = played_here(@event, seed: 2)
    dropped, table = change_the_site(computer)
    open_update(computer)
    see_after_work("changed")

    within("#update table") do
      assert_selector "tr", text: "#{dropped.name} Playing Dropped"
      assert_selector "tr", text: /Table #{table.number}: result.+won/m
      assert_selector "tr", text: "Round 3 Has this round Does not have it"
    end
    click_button "Use this computer"
    within("dialog") do
      assert_text "#{dropped.name}: from “Dropped” to “Playing”"
      assert_text "Round 1. Table #{table.number}: the results"
      click_button "Cancel"
    end
    before = fingerprint(@event)

    assert_no_selector "dialog"
    assert_equal before, fingerprint(@event)
    click_button "Use this computer"
    within("dialog") { click_button "Use this computer" }
    see_after_work("done")

    assert_equal computer[:body]["log"]["end"], fingerprint(@event)
  end

  # One result came in on a phone before the site went, and was entered here again.
  test "nothing on the site is missing here: said so, and this computer comes first" do
    computer = played_here(@event, limit: 3)
    result = computer[:body]["log"]["actions"].second
    table = @event.rounds.sole.pods.find_by!(number: result["table"])
    Results::Apply.call(pod: table, type: "Win", winner: EventParticipant.find(result["winner"]), by: nil)
    open_update(computer)
    see_after_work("changed")

    assert_text "The site does not have what was played here"
    assert_text "Everything on the site is on this computer too. Nothing is lost."
    assert_selector "button.btn-primary", text: "Use this computer"
    assert_selector "button.btn-secondary", text: "Keep the site"
    click_button "Use this computer"
    within("dialog") do
      assert_text "Nothing that is on the site now is lost."
      click_button "Use this computer"
    end
    see_after_work("done")
  end

  test "a penalty given on the site meanwhile: said before this computer is used, and what to do about it after" do
    computer = played_here(@event)
    table = @event.rounds.sole.pods.order(:number).first
    player = table.event_participants.last
    Infraction.create!(player: player.player, event: @event, pod: table, description: "x", penalty: :disqualification)
    open_update(computer)
    see_after_work("changed")

    assert_text "The site and this computer are not the same"
    click_button "Use this computer"
    within("dialog") do
      assert_text "Round 1. #{player.name}: the penalty given on the site no longer counts in the result"
      click_button "Use this computer"
    end
    see_after_work("done")

    assert_text "Still to put right on the site"
    assert_text "Round 1, #{player.name}: delete the penalty and give it again."
  end

  test "keeping the site says what is left out, and saves a file with it first" do
    computer = played_here(@event, seed: 2)
    change_the_site(computer)
    before = fingerprint(@event)
    open_update(computer)
    see_after_work("changed")
    click_button "Keep the site"
    within("dialog") do
      assert_text(/Played here: \d+ rounds, \d+ tables/)
      assert_text "Round 2, with its tables and results"
      click_button "Keep the site"
    end

    assert_equal(["kept_site"], eventually { outcomes.presence })
    assert_match(/\Agrindin-friday-round-1-\d{4}\.json\z/, page.evaluate_script("window.saved").sole)
    assert_equal before, fingerprint(@event)
    assert_equal "kept_site", NoInternet::Update.sole.state
  end

  test "the site changes again after the person chose: shown once more" do
    computer = played_here(@event, seed: 2)
    change_the_site(computer)
    open_update(computer)
    see_after_work("changed")
    click_button "Use this computer"
    within("dialog") { click_button "Use this computer" }
    see("writing")
    Registrations::Drop.call(participant: @event.event_participants.enrolled.order(:id).last, by: @owner)
    see_after_work("changed")

    assert_text "The site changed again. Look at it once more and choose."
  end

  test "the site would make other tables: people already played, so this computer comes first" do
    open_update(with_other_tables)
    see_after_work("different")

    assert_text "The site would make other tables"
    assert_selector "th", text: /the site would make/i
    click_button "Use this computer"
    within("dialog") { assert_text "Nothing that is on the site now is lost." }
  end

  test "the connection goes in the middle: it goes on by itself, and nothing is done twice" do
    computer = played_here(@event)
    open_update(computer)
    see("checking")
    cut_line
    see("lost")

    assert_text "The site already has what was sent."
    site_works
    line_back
    see("ready")
    # The answer never leaves this computer.
    cut_line("(method) => method === 'PATCH'")
    click_button "Update now"
    see("lost")
    line_back
    see("ready")

    assert_text "Your answer did not reach the site. Choose again."
    # And now it arrives, but the site's word does not.
    lose_the_next_answer("PATCH")
    click_button "Update now"
    see_after_work("done")

    assert_equal 1, NoInternet::Update.count
    assert_equal 1, AuditEvent.where(action: "updated_from_emergency").count
  end

  test "without the site from the start, and with something else answering in its place" do
    computer = played_here(@event)
    open_update(computer)
    page.execute_script("window.stop()")
    cut_line
    page.execute_script("window.mount()")
    see("lost")

    assert_text "Nothing has changed on the site. This page tries again by itself."
    # A venue's sign-in page answers everything, with a page of its own.
    page.execute_script(<<~JS)
      window.real = window.fetch
      window.cut = null
      window.fetch = async () => new Response("<html>Welcome to our Wi-Fi</html>", { status: 200 })
      window.stop(); window.mount()
    JS
    see("lost")
    page.execute_script("window.fetch = window.real")
    click_button "Try now"
    see_after_work("ready")
  end

  test "signed out: signing in on the other tab is enough, it goes on by itself" do
    computer = played_here(@event)
    open_update(computer)
    see_after_work("ready")
    @owner.sessions.destroy_all
    click_button "Update now"
    see("signed_out")
    other = window_opened_by { click_link "Sign in" }
    within_window(other) do
      fill_in "session_email_address", with: @owner.email_address
      fill_in "session_password", with: "password123"
      click_button "Sign in"

      assert_text I18n.t("flash.notice.signed_in")
    end
    other.close
    # Headless Chrome shows every tab at once: the return is told by hand.
    page.execute_script("document.dispatchEvent(new Event('visibilitychange'))")
    see("ready")
    # The form token is another one since the new session: asked for again, unseen.
    click_button "Update now"
    see_after_work("done")
  end

  test "somebody without the event is told which account it takes" do
    computer = played_here(@event)
    open_update(computer)
    see_after_work("ready")
    Session.where(user: @owner).update_all(user_id: users(:player_one).id) # rubocop:disable Rails/SkipsModelValidations
    click_button "Update now"
    see("not_found")

    assert_text "This account cannot update the event"
  end

  test "another computer has the event: only compared, and it goes on when the event is taken back" do
    computer = played_here(@event)
    NoInternet::Hold.take(@event, by: @owner, laptop: laptop(computer))
    NoInternet::Hold.take_back(@event, by: @owner)
    NoInternet::Hold.take(@event, by: @owner, laptop: SecureRandom.uuid)
    open_update(computer, held: true)
    see_after_work("taken")

    assert_text "#{@owner.name} started it there"
    assert_no_button "Update now"
    NoInternet::Hold.take_back(@event, by: @owner)
    line_back # sooner than its quarter of a minute
    see("ready")

    assert_text "An organizer took the event back from this computer."
    # Taken again between the look and the answer.
    NoInternet::Hold.take(@event, by: @owner, laptop: SecureRandom.uuid)
    click_button "Update now"
    see("taken")
  end

  test "a fault of the site: nothing written, try again or keep the site" do
    computer = played_here(@event)
    open_update(computer)
    see("checking")
    NoInternet::Update.sole.tap { |update| update.log["base"] = "damaged" }.save!
    assert_error_reported(NoInternet::Shape::Invalid) { site_works }
    see("failed")

    assert_button "Keep the site"
    NoInternet::Update.delete_all
    click_button "Try again"
    see_after_work("ready")
  end

  test "a list the site cannot read, older or damaged; and a site that cannot now" do
    computer = played_here(@event, limit: 3)
    body = computer[:body]
    open_update({ **computer, body: { **body, "log" => { **body["log"], "version" => 0 } } })
    see("too_old")
    open_update({ **computer, body: { **body, "played" => { **body["played"], "players" => {} } } })
    see("unreadable")
    page.execute_script("window.fetch = async () => new Response('Bad gateway', { status: 502 }); stop(); mount()")
    see("trouble")
  end

  test "the engine did not start: it is brought back all the same" do
    computer = played_here(@event)
    open_update(computer, engine: false)
    see_after_work("ready")
    click_button "Update now"
    see_after_work("done")

    assert_text "Done. On the site: Round #{@event.rounds.maximum(:number)}."
  end

  test "back to the round at any moment, touching nothing" do
    open_update(played_here(@event))
    see_after_work("ready")
    click_button "Back to the round"

    assert_equal [nil], outcomes
  end

  test "module off: an event a computer holds still comes back" do
    computer = played_here(@event)
    NoInternet::Hold.take(@event, by: @owner, laptop: laptop(computer))
    open_update(computer, held: true)
    page.execute_script("window.stop()")
    Features.settings = Features.settings.merge(no_internet: false)
    page.execute_script("window.mount()")
    see_after_work("ready")
    click_button "Update now"
    see_after_work("done")
  end

  # What the site can answer (Compare, Report, DataController), one by one; whatever has no sentence shows its key.
  DIFFERENCES = [
    { kind: "state", site: "finished", computer: "swiss" },
    { kind: "state", site: "draft", computer: "single_elimination" },
    { kind: "player", player: "Ana", site: "dropped", computer: "playing" },
    { kind: "fixed_table", player: "Ana", site: 4, computer: nil },
    { kind: "only_site", round: 3 }, { kind: "only_computer", round: 4 },
    { kind: "stage", round: 1, site: "closed", computer: "started" },
    { kind: "stage", round: 2, site: "not_published", computer: "published" },
    { kind: "seats", round: 2, table: 1, site: %w[Ana Rui], computer: nil },
    { kind: "byes", round: 2, site: %w[Ana], computer: [] },
    { kind: "result", round: 1, table: 1, site: { type: "Win", winner: "Ana", penalties: %w[Rui] }, computer: nil },
    { kind: "result", round: 1, table: 2, site: { type: "Advance", winner: "Ana" }, computer: { type: "Draw" } },
    { kind: "result", round: 1, table: 3, site: { type: "Penalty" }, computer: { type: "Win", winner: "Rui" } },
    { kind: "penalty", round: 1, player: "Ana", site: true, computer: false },
    { kind: "penalty", round: 2, player: "Rui", site: false, computer: true },
    { kind: "more", count: 7 }
  ].freeze
  REFUSED = [*NoInternet::Actions::FIELDS.keys.map { |what| { kind: "refused", do: what, round: 1, table: 2 } },
             { kind: "round", round: 2, do: "close" }].freeze
  BLOCKED = %w[finished canceled settings players rounds tables registration_open].freeze
  ERRORS = %w[sign_in switched_off not_found too_large try_later form_token taken trouble invalid].freeze

  test "everything the site can say has its sentence, in the three languages, and no word of the machine" do
    computer = played_here(@event, limit: 0)
    I18n.available_locales.each do |locale|
      open_update(computer, locale: locale)
      answers =
        [report("changed", differences: DIFFERENCES), *REFUSED.map { |one| report("different", differences: [one]) },
         *BLOCKED.map { |why| report("changed", differences: DIFFERENCES.last(1), blocked: why) },
         report("ready", overruled: [{ round: 1, table: 2 }, { round: 1, table: 3 }], position: 1),
         report("ready", position: 0, brought: true), report("further"),
         report("up_to_date"), report("done", differences: DIFFERENCES),
         report("changed", differences: DIFFERENCES.select { |one| one[:kind] == "only_computer" }),
         report("failed"), *ERRORS.map { |error| { error: error } }]
      answers.each do |answer|
        said = said_about(answer)

        assert_operator said.length, :>, 20
        assert_no_match(/\b[a-z_]+\.[a-z_]+\b(?<!grindinstation\.gg)|%\{|undefined|null|NaN/, said,
                        "#{locale}: #{answer}")
      end
      texts = I18n.t("no_internet.update", locale: locale).to_json

      assert_no_match(/\b(log|fingerprint|engine|sync|hash|json|server)\b|—/i, texts)
    end
  end

  private

  def report(state, choices: %w[use_this_computer keep_site], **report)
    { id: 1, state: state, working: false, choices: choices, taken_by: nil, report: report }
  end

  # The screen and, where there is one, the question before each choice.
  def said_about(answer) # rubocop:disable Metrics/MethodLength -- one script
    page.evaluate_async_script(<<~JS, answer)
      const [answer, done] = arguments
      const known = { module_on: true, hold: null, token: "x", engine: parcel.log.engine, fingerprint: parcel.log.end }
      window.fetch = async (address, { method }) => new Response(JSON.stringify(method === "GET" ? known : answer), { status: answer.error ? 422 : 200 })
      stop()
      window.kept ??= {}
      mount()
      const place = document.getElementById("update")
      const look = () => {
        if (["sending", undefined].includes(place.dataset.update)) return setTimeout(look, 20)
        const said = [place.innerText]
        for (const button of place.querySelectorAll("section button")) {
          button.click()
          const dialog = document.querySelector("dialog")
          said.push(dialog.innerText)
          dialog.close()
        }
        done(said.join("\\n"))
      }
      look()
    JS
  end

  def laptop(computer) = computer[:body]["log"]["laptop"]

  def updated(computer)
    open_update(computer)
    see_after_work("ready")
    click_button "Update now"
    see_after_work("done")
  end

  # Somebody with a phone: a result other than the computer's, and a player gone.
  def change_the_site(computer) # rubocop:disable Metrics/AbcSize
    here = computer[:body]["played"]
    table = @event.rounds.sole.pods.order(:number).first
    winner = table.event_participants.reject { |one| here["rounds"][0]["results"][one.id] == "Win" }.last
    Events::SubmitResultJob.perform_now(type: "Win", event_participant: winner, round: table.round, pod: table,
                                        by: @owner)
    dropped = @event.event_participants.order(:id).find { |one| !here["players"][one.id]["dropped"] }
    Registrations::Drop.call(participant: dropped, by: @owner)
    [dropped, table]
  end

  # As if the site paired otherwise: in the round just made here two players are in each other's place.
  def with_other_tables # rubocop:disable Metrics/AbcSize
    computer = played_here(@event, limit: 0) { |one| one.play(limit: 1) until one.round["number"] == 2 }
    body = computer[:body]
    tables = body["played"]["rounds"].last["tables"]
    tables[0]["seats"][0], tables[1]["seats"][0] = tables[1]["seats"][0], tables[0]["seats"][0]
    code = NoInternet::Fingerprint.digest(body["played"])
    body["log"]["actions"].last["fingerprint"] = body["log"]["end"] = code
    computer
  end

  def eventually
    20.times { (value = yield) ? (return value) : sleep(0.1) }
    yield
  end
end
