# frozen_string_literal: true

module Organizer
  class TournamentsController < OrganizerController # rubocop:disable Metrics/ClassLength
    include NewEventForm

    public_actions :index
    require_organizer only: %i[new create]
    allow_roles :organizer, only: :edit
    allow_roles :organizer, :judge, only: %i[update reopen]
    allow_roles :organizer, :judge, :scorekeeper, :caster, only: :show
    # New and Settings are full pages (the tournament page's Settings tab), never the modal.
    layout "application"

    PAST_STATES = %i[finished canceled].freeze

    # Active (not finished/canceled) or, with ?past=1, past tournaments as cards.
    def index
      @past = params[:past].present?
      scope = Tournament.with_attached_cover.staffed_by(current_user).preload(:rounds)
      @tournaments =
        if @past then scope.where(state: PAST_STATES).order(start_time: :desc)
        else scope.where.not(state: PAST_STATES).order(:start_time)
        end
      Event.load_players_counts(@tournaments)
    end

    def show
      @tournament =
        Tournament
          .staffed_by(current_user)
          .with_attached_cover
          .preload(
            rounds: :pods,
            event_participants: { player: :user }
          ).find(params[:id])
    rescue ActiveRecord::RecordNotFound
      redirect_to url_for(action: :index), alert: t("flash.alert.not_authorized_tournament")
    end

    def new
      @tournament = new_event(Tournament)
    end

    def edit
      @tournament = Tournament.staffed_by(current_user).with_attached_cover.find params[:id]
    end

    def create
      attributes = tournament_params.merge(event_organizer: current_organizer)
      circuit_choice = take_circuit_choice(attributes)
      # While 1v1 is paused (config/features.yml) every new tournament is multiplayer, whatever was sent.
      attributes = attributes.merge(format: "multiplayer") unless Features.on?(:one_v_one)
      if attributes[:game_format].present? && attributes[:format].blank?
        attributes[:format] = Tournament.format_for_game(attributes[:game_format])
      end
      @tournament = Tournament.new(attributes)

      if @tournament.save
        Events::FeaturedRequest.record(@tournament)
        event_created(@tournament)
        apply_circuit_choice(@tournament, circuit_choice)
      else
        render :new, status: :unprocessable_entity
      end
    end

    def update
      @tournament = Tournament.staffed_by(current_user).with_attached_cover.find params[:id]
      # The format is chosen at creation only (the model refuses a change too). A judge moves the state along
      # (close registrations, start the swiss, cut, finish) and changes nothing else.
      attributes = tournament_params.except(:format)
      attributes = attributes.slice(:state) if staff_role(@tournament) != "organizer"
      circuit_choice = take_circuit_choice(attributes)
      @tournament.attributes = attributes
      if canceled_by_a_judge? || swiss_still_open?
        return redirect_to [:organizer, @tournament], alert: t("flash.alert.not_allowed")
      end

      saved = save_in_turn(attributes)
      return redirect_to [:organizer, @tournament], alert: t("flash.alert.#{@refused_step}") if @refused_step
      return not_saved unless saved

      audit_settings(@tournament)
      Events::Control.tell_players_canceled(@tournament, by: current_user) if canceled_now?
      redirect_after_update
      apply_circuit_choice(@tournament, circuit_choice)
    end

    # A finished tournament goes back to its last round so a result can be corrected; closing it again finishes.
    def reopen
      @tournament = Tournament.staffed_by(current_user).find params[:id]
      unless Tournaments::Reopen.allowed?(@tournament)
        return redirect_to [:organizer, @tournament], alert: t("flash.alert.not_allowed")
      end

      last = Tournaments::Reopen.call(@tournament, by: current_user)
      redirect_to [:organizer, @tournament, last.becomes(Round)], notice: t("flash.notice.tournament_reopened")
    end

    private

    # One at a time: with two staff pressing at once the second waits for the row and reads it again. A step (start, cut,
    # finish) finds itself taken and changes nothing; settings are checked against the event as it is now, not as it was
    # before somebody started it.
    def save_in_turn(attributes)
      Tournament.transaction do
        NoInternet.refuse_held!(@tournament.reload(lock: true))
        @tournament.attributes = attributes
        @refused_step = refused_step
        @tournament.fit_the_cut! if making_the_cut? && !@refused_step
        (!@refused_step && @tournament.save) || raise(ActiveRecord::Rollback)
      end
    end

    # The settings page with what is wrong; a judge has no settings to put right, so only why the step was refused.
    def not_saved
      @tournament.restore_attributes(%w[state]) # the page is of the state it is still in
      return render(:edit, status: :unprocessable_entity) if staff_role(@tournament) == "organizer"

      redirect_to [:organizer, @tournament], alert: @tournament.errors.full_messages.to_sentence
    end

    def refused_step
      return "cut_already_made" if finish_over_the_cut?

      "too_few_for_a_cut" if making_the_cut? && @tournament.cut_that_fits.nil?
    end

    def making_the_cut? = @tournament.state_changed? && @tournament.single_elimination?

    # Finish without cut from a page drawn before the cut was made: closing the final is what ends the event then.
    def finish_over_the_cut?
      @tournament.state_changed? && @tournament.finished? && @tournament.state_was == "single_elimination"
    end

    # Canceling takes the event off the site for good (only an admin restores it): the organizer's alone.
    def canceled_by_a_judge?
      @tournament.state_changed? && @tournament.canceled? && staff_role(@tournament) != "organizer"
    end

    def canceled_now? = @tournament.canceled? && @tournament.state_previously_changed?

    # The cut and the finish wait for the last swiss round to be closed: a page left open since before an Undo still
    # shows their buttons.
    def swiss_still_open?
      return false unless @tournament.state_was == "swiss" && %w[single_elimination finished].include?(@tournament.state)

      last = @tournament.rounds.max_by(&:number)
      !(last.is_a?(SwissRound) && last.past? && last.last_swiss_round?)
    end

    # The start and the cut open the round they made, where Publish is.
    def redirect_after_update
      round = @tournament.rounds.max_by(&:number) if @tournament.state_previously_changed? && @tournament.ongoing?
      return redirect_to [:organizer, @tournament], notice: t("flash.notice.tournament_updated") unless round&.persisted?

      redirect_to [:organizer, @tournament, round.becomes(Round)], notice: started_notice
    end

    def started_notice
      return t("flash.notice.tournament_started") if @tournament.swiss?
      return t("flash.notice.tournament_advanced") unless @tournament.cut_was

      t("flash.notice.cut_made_smaller", size: @tournament.top_cut_size, was: @tournament.cut_was)
    end

    # cut_was: undoing a cut that was made smaller brings the announced one back (RoundsController#destroy); start_marks:
    # so does undoing round 1 with what the start did by itself.
    def audit_settings(tournament)
      if tournament.state_previously_changed?
        from, to = tournament.state_previous_change
        Audit.record(:event_state_changed, subject: tournament, event: tournament, from: from, to: to,
                                           **tournament.start_marks, **{ cut_was: tournament.cut_was }.compact)
      end
      Events::FeaturedRequest.record(tournament)
      return unless tournament.saved_change_to_featured?

      Audit.record(:featured_changed, subject: tournament, event: tournament, featured: tournament.featured)
    end

    # Road to Euro's tickets only while its module is on, never on a tournament an admin took off the Road.
    def tournament_params
      attributes = params.expect(tournament: Tournament::SETTINGS_ATTRIBUTES)
      Features.on?(:road) && !@tournament&.road_excluded ? attributes : attributes.except(:road_ticket_count)
    end
  end
end
