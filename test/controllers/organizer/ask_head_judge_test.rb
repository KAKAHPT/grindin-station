# frozen_string_literal: true

require "test_helper"

module Organizer
  # "Ask the head judge" on a call: who sees which buttons, what the card says and what an old page is answered.
  class AskHeadJudgeTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
    include PushDevices

    RULING = "O efeito não resolve, a criatura já tinha saído."

    setup do
      @event = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
      @round = @event.rounds.create!(type: SwissRound, number: 1)
      @round.update!(published: true, started_at: Time.current)
      @pod, @other = @round.pods.order(:number).to_a
      users(:organizer_user).update!(name: "Ana Couto")
      @miguel = staff("Miguel Sá")
      @teresa = staff("Teresa Gil", head_judge: true)
      @tiago = @pod.event_participants.first
      @tiago.player.user.update!(name: "Tiago Reis")
      @call = @event.judge_calls.create!(pod: @pod, participant: @tiago, reason: "Discordam se resolve")
      @call.acknowledge!(by: @miguel)
      sign_in(@miguel)
    end

    test "the button and its window in three languages" do
      { "en" => ["Ask the head judge", "Ask the head judge, table 1", "Teresa Gil gets a notice under the bell.",
                 "What you ruled", "It is a player's appeal", %w[Ask Back]],
        "pt" => ["Pedir ao juiz principal", "Pedir ao juiz principal, mesa 1", "Teresa Gil recebe o aviso no sininho.",
                 "O que decidiste", "É um recurso do jogador", %w[Pedir Voltar]],
        "es" => ["Consultar al juez principal", "Consultar al juez principal, mesa 1",
                 "Teresa Gil recibe el aviso en la campana.", "Lo que has decidido", "Es una apelación del jugador",
                 %w[Consultar Volver]] }.each do |locale, (button, title, told, ruling, appeal, buttons)|
        center(locale: locale)
        assert_select "[data-judge-ask]", text: button
        assert_select "dialog[data-judge-ask-dialog]" do
          assert_select "h3", text: title
          assert_select "p", text: told
          assert_select "label", text: ruling
          assert_select "textarea[name=ruling][required][maxlength='300']"
          assert_select ".switch-row", text: appeal
          assert_select "input[type=checkbox][role=switch][name=appeal]:not([checked])"
          assert_equal(buttons, css_select("dialog[data-judge-ask-dialog] form > div:last-child button").map do |item|
            item.text.strip
          end)
        end
      end
    end

    test "the window says the phone only when the head judge has notices on it" do
      with_push do
        push_device_of(@teresa)
        center(locale: "pt")
        assert_select "[data-judge-ask-dialog] p", text: "Teresa Gil recebe o aviso no telemóvel."
      end
    end

    test "the head judge reads who ruled what and decides; the judge who asked is free again" do
      ask(appeal: "1")
      assert_redirected_to center_path
      assert_equal "Your request went to Teresa Gil.", flash[:notice]

      sign_in(@teresa)
      center(locale: "pt")
      assert_select "[data-judge-call=acknowledged]" do
        assert_select "[data-judge-on-call]", text: "Teresa Gil, juiz principal"
        assert_select "p", text: /Teresa Gil, juiz principal\s+· Chamou Tiago Reis/
        assert_select "[data-judge-ruling] p:first-child", text: "Recurso"
        assert_select "[data-judge-ruling] p:last-child", text: "Miguel Sá decidiu: #{RULING}"
        assert_equal(["Manter decisão", "Mudar decisão"],
                     css_select("[data-judge-resolve]").map { |button| button.text.strip })
        assert_select "[data-judge-ask], [data-judge-resolve=true]", count: 0
        assert_select "[data-judge-assign]", count: 1
        assert_select "[data-judge-assign] button", text: "Miguel Sá", count: 0
      end
      assert_equal %w[free busy], [state_of(@miguel), state_of(@teresa)]

      decide("changed", minutes: 3)
      assert_equal ["closed", "changed", @teresa, 3],
                   [@call.reload.status, @call.ruling_outcome, @call.acknowledged_by, @pod.reload.extra_time]
    end

    test "both answers ask about the extra time first and carry what was decided" do
      ask
      @call.reload.start_timer!
      sign_in(@teresa)
      center

      %w[kept changed].each do |outcome|
        dialog = css_select("[data-judge-resolve-dialog=#{outcome}]").sole
        carried = dialog.css("form").map { |form| form.at_css("input[name=outcome]")["value"] }
        assert_equal [outcome] * 7, carried
      end
    end

    test "a request that is no appeal says so, and everybody else sees who has it with no button to decide" do
      ask
      center(locale: "pt")

      assert_select "[data-judge-ruling] p:first-child", text: "Pedido ao juiz principal"
      assert_select "[data-judge-resolve], [data-judge-assign], [data-judge-ask]", count: 0
      assert_select "[data-judge-call] [data-table-menu]", count: 1
      decide("kept")
      assert_equal "Essa chamada foi passada a Teresa Gil.", flash[:alert]
      patch assign_organizer_tournament_judge_call_path(@event, @call), params: { user_id: @miguel.id }
      assert_equal "Essa chamada foi passada a Teresa Gil.", flash[:alert]
      assert_equal ["acknowledged", @teresa], [@call.reload.status, @call.acknowledged_by]
    end

    test "the organizer decides too, and an old page's Resolved closes nothing" do
      ask
      sign_in(users(:organizer_user))
      center
      assert_select "[data-judge-resolve]", count: 2
      patch close_organizer_tournament_judge_call_path(@event, @call)
      assert_equal "This call was passed to Teresa Gil.", flash[:alert]

      decide("kept")
      assert_equal ["kept", "Ana Couto"], [@call.reload.ruling_outcome, @call.acknowledged_by.name]
    end

    test "an organizer gives it to another judge, who then decides, with no title beside the name" do
      rui = staff("Rui Lima")
      ask
      sign_in(users(:organizer_user))
      patch assign_organizer_tournament_judge_call_path(@event, @call), params: { user_id: rui.id }
      sign_in(rui)
      center(locale: "pt")

      assert_select "[data-judge-on-call]", text: "Rui Lima"
      assert_select "[data-judge-ruling]", text: /Pedido ao juiz principal\s+Miguel Sá decidiu/
      assert_select "[data-judge-resolve]", count: 2
    end

    test "the round waits for a request nobody answers: the judge who asked takes it back and resolves it" do
      ask
      [@pod, @other].each { |pod| Results::Apply.call(pod: pod, type: "Draw") }
      assert_not @round.reload.closable?
      { "en" => "Cancel request", "pt" => "Anular pedido", "es" => "Anular consulta" }.each do |locale, words|
        center(locale: locale)
        assert_select "[data-judge-take-back]", count: 1, text: words
      end

      patch take_back_organizer_tournament_judge_call_path(@event, @call)
      assert_redirected_to center_path
      assert_equal "La llamada vuelve a ser tuya.", flash[:notice]
      center(locale: "en")
      assert_select "[data-judge-ruling], [data-judge-take-back]", count: 0
      patch close_organizer_tournament_judge_call_path(@event, @call)
      assert_predicate Round.find(@round.id), :closable?
    end

    test "nobody else takes the request back" do
      ask
      [@teresa, staff("Rui Lima"), users(:organizer_user)].each do |user|
        sign_in(user)
        center
        assert_select "[data-judge-take-back]", count: 0
        patch take_back_organizer_tournament_judge_call_path(@event, @call)
        assert_equal "This call was passed to Teresa Gil.", flash[:alert]
      end
      assert_equal @teresa, @call.reload.acknowledged_by
    end

    test "without a head judge every word says organizer, and the owner has nobody to ask" do
      @event.event_staff.find_by!(user: @teresa).destroy!
      center(locale: "pt")
      assert_select "[data-judge-ask]", text: "Pedir ao organizador"
      assert_select "[data-judge-ask-dialog] h3", text: "Pedir ao organizador, mesa 1"

      sign_in(users(:organizer_user))
      center
      assert_select "[data-judge-ask]", count: 0
      sign_in(@miguel)
      ask
      center(locale: "pt")
      assert_select "[data-judge-on-call]", text: "Ana Couto, organizador"
      assert_select "[data-judge-ruling] p:first-child", text: "Pedido ao organizador"
    end

    test "no button for the head judge, on a call they have, nor on one still waiting" do
      waiting = JudgeCalls::Open.call(event: @event, pod: @other, reason: "Rules")
      center
      assert_select "##{ActionView::RecordIdentifier.dom_id(waiting)} [data-judge-ask]", count: 0
      assert_select "[data-judge-ask]", count: 1

      @call.reload.assign!(to: @teresa)
      center
      assert_select "[data-judge-ask]", count: 0
    end

    test "an old page is answered with a sentence and changes nothing" do
      ask(ruling: " ")
      assert_equal "Write what you ruled, in up to 300 characters.", flash[:alert]
      ask
      second = staff("Rui Lima")
      sign_in(second)
      ask(ruling: "It resolves")
      assert_equal "This call was passed to Teresa Gil.", flash[:alert]
      assert_equal RULING, @call.reload.ruling

      @call.settle!(by: @teresa)
      ask
      assert_equal I18n.t("flash.alert.judge_call_closed"), flash[:alert]
      assert_redirected_to center_path
    end

    test "a call without a table is passed on too, and closes at once with either answer" do
      @call.reload.update_columns(pod_id: nil) # rubocop:disable Rails/SkipsModelValidations
      center
      assert_select "[data-judge-ask-dialog] h3", text: "Ask the head judge"
      ask
      sign_in(@teresa)
      center
      assert_select "[data-judge-resolve-dialog]", count: 0
      assert_select "form:has([data-judge-resolve=kept]) input[name=outcome][value=kept]"
      assert_select "form:has([data-judge-resolve=changed]) input[name=outcome][value=changed]"
    end

    test "a result the staff enter closes it, with nothing said of the ruling" do
      ask
      sign_in(users(:organizer_user))
      post organizer_tournament_round_pod_results_path(@event, @round, @pod),
           params: { result: { type: "Win", event_participant_id: @tiago.id } }

      assert_equal ["closed", nil], [@call.reload.status, @call.ruling_outcome]
      center(locale: "pt")
      assert_select "[data-judge-history] [data-judge-asked]",
                    text: "Pedido ao juiz principal: Miguel Sá decidiu «#{RULING.chop}»."
    end

    test "the latest calls, the round's window and the infraction document say how it ended" do
      ask(appeal: "1")
      sign_in(@teresa)
      decide("kept")
      line = "Recurso: Miguel Sá decidiu «#{RULING.chop}». Teresa Gil manteve a decisão."

      center(locale: "pt")
      assert_select "[data-judge-history] [data-judge-asked]", text: line
      get organizer_tournament_infraction_log_path(@event, round: 1, locale: "pt")
      assert_select "[data-log-row=call]", text: /#{Regexp.escape(line)}/
      finish
      get organizer_tournament_infraction_document_path(@event, locale: "pt")
      assert_select "[data-doc-call]", text: /Discordam se resolve\s*#{Regexp.escape(line)}/
    end

    test "a removed account is named nowhere" do
      ask
      sign_in(@teresa)
      decide("changed")
      [@miguel, @teresa].each { |user| Accounts::Anonymize.call(user: user) }
      sign_in(users(:organizer_user))
      center(locale: "pt")

      assert_select "[data-judge-asked]", text: /: Jogador removido decidiu «.*»\. Jogador removido mudou a decisão/
      assert_no_match(/Miguel Sá|Teresa Gil/, response.body)
    end

    test "another event's call is not found, and a scorekeeper gets nowhere" do
      other = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      call = other.judge_calls.create!(reason: "Rules")
      patch ask_head_organizer_tournament_judge_call_path(@event, call), params: { ruling: "No" }
      assert_response :not_found

      sign_in(staff("Score", role: "scorekeeper"))
      ask
      assert_equal I18n.t("flash.alert.not_allowed"), flash[:alert]
      assert_nil @call.reload.asked_at
    end

    test "a league's call is passed on from its Judge Center tab, by the game's number" do
      league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      pod = LeagueBuilder.fill_table!(league, league.event_participants.to_a)
      EventStaff.create!(event: league, user: @miguel, role: "judge")
      call = JudgeCalls::Open.call(event: league, pod: pod, reason: "Rules")
      call.acknowledge!(by: @miguel)

      get organizer_league_path(league, tab: "judge", locale: "pt")
      assert_select "[data-judge-ask-dialog] h3", text: "Pedir ao organizador, jogo 1"
      patch ask_head_organizer_league_judge_call_path(league, call), params: { ruling: "Não resolve" }
      assert_redirected_to organizer_league_path(league, tab: "judge")
      sign_in(users(:organizer_user))
      sign_in(@miguel)
      patch take_back_organizer_league_judge_call_path(league, call)
      assert_equal @miguel, call.reload.acknowledged_by
      patch ask_head_organizer_league_judge_call_path(league, call), params: { ruling: "Não resolve" }
      sign_in(users(:organizer_user))
      patch close_organizer_league_judge_call_path(league, call), params: { outcome: "kept" }
      assert_equal %w[closed kept], [call.reload.status, call.ruling_outcome]
    end

    private

    def staff(name, role: "judge", **)
      User.create!(name: name, email_address: "#{SecureRandom.hex(4)}@example.com", password: "password123")
        .tap { |user| EventStaff.create!(event: @event, user: user, role: role, **) }
    end

    def sign_in(user)
      delete session_path
      user.update!(password: "password123")
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end

    def ask(ruling: RULING, **more)
      patch ask_head_organizer_tournament_judge_call_path(@event, @call), params: { ruling: ruling, **more }
    end

    def decide(outcome, **more)
      patch close_organizer_tournament_judge_call_path(@event, @call), params: { outcome: outcome, **more }
    end

    def state_of(judge)
      css_select("section[data-judge-who] [data-judge]").find { |row| row.text.include?(judge.name) }["data-judge"]
    end

    def finish
      @event.update_columns(state: "finished") # rubocop:disable Rails/SkipsModelValidations
    end

    def center_path(**) = organizer_tournament_judge_calls_path(@event, **)
    def center(**) = get(center_path(**))
  end
end
