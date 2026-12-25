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
      event = load_tournament
      event_participant = event.event_participants.includes(:player).find(
        params[:event_participant_id]
      )
      @infraction = Infraction.find_by!(event: event, player: event_participant.player, id: params[:id])
      message =
        if @infraction.destroy
          audit_infraction(:infraction_removed, event_participant)
          { notice: t("organizer.infractions.removed") }
        else
          { alert: t("organizer.infractions.not_removed") }
        end

      redirect_to [:organizer, @infraction.event, :event_participants, { layout: "application" }], **message
    end

    private

    def page_again = infraction_back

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

    # Recorded from the Judge Center (back: "judge"): back there; otherwise to the roster.
    def infraction_back
      return helpers.judge_center_path_for(@infraction.event) if params[:back] == "judge"

      [:organizer, @infraction.event, :event_participants, { layout: "application" }]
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
