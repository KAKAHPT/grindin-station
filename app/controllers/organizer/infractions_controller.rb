# frozen_string_literal: true

module Organizer
  class InfractionsController < OrganizerController
    include SameMoment

    # The dialog inside the modal frame; opened as a page (typed URL, reload, new tab), a whole page.
    layout :modal_layout
    allow_roles :organizer, :judge

    def index
      @event_participant = load_tournament.event_participants.find(params[:event_participant_id])
      @infractions = Infraction.where(
        player_id: @event_participant.player_id,
        event_id: @event_participant.event_id
      )
    end

    def new
      player = load_player
      pod = load_pod
      event = pod&.event || load_tournament
      @infraction = Infraction.new(player: player, pod: pod, event: event, **prefill(event))
    end

    def create
      @infraction = Infraction.new(event: load_tournament)
      @infraction.attributes = infraction_params
      @infraction.given_by = Current.user
      participant = check_event_scope!(@infraction.player_id, @infraction.pod_id)

      if @infraction.save
        audit_infraction(:infraction_added, participant)
        redirect_to infraction_back, **added_message
      else
        render :new, status: :unprocessable_entity, layout: modal_layout
      end
    end

    def destroy
      own = { event: load_tournament, player: load_participant.player, id: params[:id] }
      @infraction = params[:back] == "sheet" ? Infraction.find_by(own) : Infraction.find_by!(own)
      # nil: taken back already, by another judge; the sheet is drawn without it.
      message = @infraction ? take_back(load_participant) : {}
      redirect_to infraction_back, **message
    end

    private

    def page_again = infraction_back

    def load_participant
      load_tournament.event_participants.includes(:player).find(params[:event_participant_id])
    end

    def take_back(participant)
      return { alert: t("organizer.infractions.not_removed") } unless @infraction.destroy

      audit_infraction(:infraction_removed, participant)
      # Only a penalty with a bar at a table redraws the pages by itself (Infraction).
      LiveBroadcasts.refresh_judge_center(@infraction.event_id)
      { notice: t("organizer.infractions.removed") }
    end

    # A cut table that lost its winner needs another one: closed already, the final places wait for it.
    def added_message
      pod = @infraction.pod
      without_winner = pod && pod.round.reload.winnerless?(pod.reload)
      return { alert: t("flash.alert.table_without_winner", table: pod.number) } if without_winner
      return { notice: t("flash.notice.infraction_added") } unless @infraction.disqualifies?

      { notice: t("flash.notice.player_disqualified", name: @infraction.player.name) }
    end

    # A deck check that found a problem opens the form filled in (kind, category, what was wrong). Only a real kind
    # with one of its own categories is taken; anything else leaves the form's defaults.
    def prefill(event)
      kind = params[:kind].presence_in(Infraction.kinds.keys)
      category = params[:category].presence_in(Infraction.categories.keys)
      return {} unless kind_of_category?(kind, category)

      { kind: kind, category: category, description: deck_check_text(event) }.compact
    end

    # A deck check's "what was wrong" (Problem found → penalty), only from a check of this event.
    def deck_check_text(event)
      return if params[:deck_check].blank? || event.nil?

      event.deck_checks.find_by(id: params[:deck_check])&.body
    end

    def kind_of_category?(kind, category)
      kind && category && Infraction.categories[category] / 100 * 100 == Infraction.kinds[kind]
    end

    # From the Judge Center (back: "judge"): back there, to the round of the table it was given at; from the player's
    # sheet ("sheet"): the sheet again, in its window; otherwise to the roster (a league's: its Players tab).
    def infraction_back
      event = load_tournament
      return helpers.judge_center_path_for(event, **judged_round(event)) if params[:back] == "judge"
      return helpers.staff_roster_path(event) unless params[:back] == "sheet"

      helpers.judge_sheet_path_for(event, load_participant, pod_id: params[:pod_id].presence, tab: "penalties")
    end

    # An earlier round of a tournament. The round being played has no number in the address, and a table with a judge's
    # call still open is on that page whatever its round.
    def judged_round(event)
      pod = @infraction&.pod
      return {} if pod.nil? || pod.open_judge_call? || !JudgeCalls::Desk.new(event).left_behind?(pod)

      { round: pod.round.number }
    end

    def infraction_params
      params.expect(infraction: %i[player_id pod_id kind category description penalty])
    end

    def audit_infraction(action, participant)
      Audit.record(action, subject: @infraction, event: @infraction.event, penalty: @infraction.penalty,
                           participant_id: participant.id)
    end

    # The player and pod must belong to this event (404 otherwise); returns the player's participation.
    def check_event_scope!(player_id, pod_id)
      participant = load_tournament.event_participants.find_by!(player_id: player_id)
      load_tournament.pods.find(pod_id) if pod_id.present?
      participant
    end

    def load_player
      load_tournament.event_participants.find_by!(player_id: params[:player_id]).player
    end

    def load_pod
      load_tournament.pods.find(params[:pod_id]) if params[:pod_id].present?
    end

    # The tournament or league the address names.
    def load_tournament
      @load_tournament ||= staffed_event
    end
  end
end
