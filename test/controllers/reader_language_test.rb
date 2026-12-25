# frozen_string_literal: true

require "test_helper"

# Staff and public pages in the reader's language: words that stayed in English (general review, 2026-12-22).
class ReaderLanguageTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
  ENGLISH = Regexp.union(/Missed Trigger|Game Play Errors|Match Loss|Round #|Finals|SWAP|PENALTY|No players found/,
                         />\s*(Search|Pairings|Participants|Cancel|Delete|Kind)\s*</)
  LOCALES = %i[en pt es].freeze

  setup do
    @organizer = users(:organizer_user)
    @event = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    @round = @event.rounds.create!(type: SwissRound, number: 1)
    @pod = @round.pods.order(:number).first
    @entry = @pod.event_participants.first
    sign_in_as(@organizer)
  end

  def sign_in_as(user)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end

  def read(path)
    get path
    assert_response :success
    assert_no_match ENGLISH, response.body, path
  end

  test "the penalty dialog and the player's list" do
    read new_organizer_tournament_infraction_path(@event, player_id: @entry.player_id, pod_id: @pod.id, locale: :pt)
    assert_select "option[value=missed_trigger]", text: "Trigger esquecido"
    assert_select "optgroup[label='Erros de torneio']"
    assert_select "option[value=match_loss]", text: "Derrota de partida"
    assert_select ".form-help", text: "Sobre algo que aconteceu na mesa 1, Ronda 1, em #{@event.name}."

    infraction = Infraction.create!(event: @event, player: @entry.player, pod: @pod, category: :missed_trigger,
                                    penalty: :warning, description: "x")
    read organizer_tournament_event_participant_infractions_path(@event, @entry, locale: :es)
    assert_select "td", text: "Trigger olvidado"

    delete organizer_tournament_event_participant_infraction_path(@event, @entry, infraction, locale: :pt)
    assert_equal "Infração apagada.", flash[:notice]
  end

  test "every kind, category and penalty has its word in the three languages" do
    keys = { kinds: Infraction.kinds, categories: Infraction.categories, penalties: Infraction.penalties }
    keys.each do |group, values|
      values.each_key do |key|
        LOCALES.each do |locale|
          assert I18n.exists?("organizer.infractions.#{group}.#{key}", locale), "#{locale} #{key}"
        end
      end
    end
  end

  test "a category of another kind is refused in the reader's language" do
    I18n.with_locale(:pt) do
      infraction = Infraction.new(event: @event, player: @entry.player, kind: :tournament_errors,
                                  category: :missed_trigger, description: "x")
      assert_not infraction.valid?
      assert_includes infraction.errors.full_messages, "Categoria não pertence a este tipo"
    end
  end

  test "the round page, its results dialog and the roster" do
    read organizer_tournament_round_path(@event, @round, locale: :pt)
    @round.update!(published: true)
    read organizer_tournament_round_path(@event, @round, locale: :es)
    read new_organizer_tournament_round_pod_result_path(@event, @round, @pod, locale: :pt)
    assert_select "option[value=Win][selected]", text: "Vitória"
    assert_select "option[value=Draw]", text: "Empate"

    read organizer_tournament_event_participants_path(@event, layout: "application", locale: :pt)
    read organizer_tournament_event_participants_path(@event, layout: "application", query: "zzz", locale: :pt)
    assert_select "[data-empty-note][data-roster-empty]", text: "Nenhum jogador encontrado."
    assert_select ".shadow-card [data-roster-empty]", count: 0
    assert_select "th", text: "W-L-D", count: 0

    # The roster's other version, a dialog.
    read organizer_tournament_event_participants_path(@event, locale: :pt)
    assert_select "caption", text: /Todos os 8 jogadores/
    assert_no_match(/W-L-D|Tournament Participants|>\s*(Rank|Player|Print|Close)\s*</, response.body)
  end

  test "round names: the timer, the slips and the cut" do
    @round.update!(published: true, started_at: Time.current)
    read play_timer_path(@event.slug, locale: :pt)
    assert_match "Ronda 1", response.body
    read slips_organizer_tournament_round_path(@event, @round, locale: :es)

    I18n.with_locale(:pt) do
      @event.update_columns(swiss_rounds_count: 1, top_cut_size: 4) # rubocop:disable Rails/SkipsModelValidations
      assert_equal "Final", @event.reload.single_elimination_round_name(2)
    end
  end

  test "the rounds file keeps its English words whatever the page's language" do
    @event.update_columns(swiss_rounds_count: 1, top_cut_size: 4) # rubocop:disable Rails/SkipsModelValidations
    TournamentBuilder.play_round!(@event.reload, winners: { 1 => 0, 2 => 0 })
    cut = @event.rounds.create!(type: SingleEliminationRound, number: 2)
    cut.update_columns(published: true, finished_at: Time.current) # rubocop:disable Rails/SkipsModelValidations

    assert_match "Finals", I18n.with_locale(:pt) { Exports::Rounds.call(@event.reload) }
  end

  test "why the judge was called, in the judge's language" do
    @round.update!(published: true, started_at: Time.current)
    @event.update!(self_report_enabled: true, result_confirmation: "one", judge_center_enabled: true)
    seats = @pod.seatings.sort_by(&:order).map(&:event_participant)
    Results::Report.call(pod: @pod, participant: seats[0], type: "Win", winner: seats[1])
    Results::Report.call(pod: @pod, participant: seats[2], type: "Draw")

    get organizer_tournament_judge_calls_path(@event, locale: :pt)

    assert_response :success
    assert_select "[data-judge-reason]",
                  text: "Resultados diferentes: o lugar 1 diz que ganhou #{seats[1].name}; o lugar 3 diz empate"
    assert_select "[data-judge-call] h3", text: /1\.º/
  end

  test "a call opened by the staff names them in the reader's language" do
    @event.update!(judge_center_enabled: true)
    @round.update!(published: true, started_at: Time.current)
    post organizer_tournament_judge_calls_path(@event, locale: :pt), params: { pod_id: @pod.id }

    get organizer_tournament_judge_calls_path(@event, locale: :es)
    assert_select "[data-judge-reason]", text: "Abierta por #{@organizer.name}"
  end

  test "the circuit form" do
    read new_organizer_circuit_path(locale: :pt)
    assert_select "button", text: "Criar circuito"
    assert_select "input[placeholder='Um nome para este circuito']"
    get new_organizer_league_path(locale: :es)
    assert_select "button", text: "Crear liga"
  end

  test "Drop on a circuit's final says who can invite again" do
    circuit = Circuit.create!(name: "C", event_organizer: event_organizers(:standard_organizer))
    final = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                    state: :registration_open)
    text = I18n.t("play.events.cancel_confirm_final")
    user = final.event_participants.first.player.user.tap { |player| player.update!(password: "password123") }
    delete session_path
    sign_in_as(user)

    get play_event_path(final.slug)
    assert_select "[data-drop-dialog] [data-drop-text]", text: I18n.t("play.events.cancel_confirm")

    final.update_columns(invitation_only: true) # rubocop:disable Rails/SkipsModelValidations
    circuit.update_columns(ending: "final", final_event_id: final.id) # rubocop:disable Rails/SkipsModelValidations
    get play_event_path(final.slug)
    assert_select "[data-drop-dialog] [data-drop-text]", text: text
  end

  test "a shared page names the address of the language it was shared in" do
    get events_path(locale: :pt)
    canonical = css_select("link[rel=canonical]").first["href"]

    assert_match(/locale=pt/, canonical)
    assert_select "meta[property='og:url'][content='#{canonical}']"
  end

  test "the organizers list never calls a date gone by Next" do
    organizer = event_organizers(:standard_organizer)
    organizer.events.destroy_all
    organizer.user.update!(handle: "orga") if organizer.user.handle.blank?
    running = LeagueBuilder.build(players: 2, organizer: organizer, name: "Running league")

    get organizers_path
    assert_select "[data-organizer-next]", text: "Playing now: #{running.name}"

    running.update_columns(state: League.states.fetch("finished")) # rubocop:disable Rails/SkipsModelValidations
    get organizers_path
    assert_select "[data-organizer-next]", count: 0

    coming = TournamentBuilder.build(players: 4, organizer: organizer, state: :registration_open)
    coming.update!(start_time: 2.days.from_now, end_time: 3.days.from_now)
    get organizers_path
    assert_select "[data-organizer-next]", text: /\ANext: #{coming.name}/
  end

  test "the site's icon is a real picture" do
    assert_operator Rails.public_path.join("favicon.ico").size, :>, 1000
  end
end
