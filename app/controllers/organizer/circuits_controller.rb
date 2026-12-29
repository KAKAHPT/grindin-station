# frozen_string_literal: true

module Organizer
  class CircuitsController < OrganizerController # rubocop:disable Metrics/ClassLength -- the circuit, its settings, Points
    TIER_FIELDS = %i[name min_players first second_to_fourth rest_of_cut].freeze

    require_organizer

    def index
      @circuits = Circuit.for_organizer(current_organizer).for_cards.page(params[:page])
    end

    def show
      @circuit = find_for_show
      load_show_lists
      load_players_counts
      @tab = desk_tab
    rescue ActiveRecord::RecordNotFound
      redirect_to [:organizer, :circuits], alert: t("flash.alert.not_authorized_circuit")
    end

    def new
      @circuit = Circuit.new
    end

    def edit
      @circuit = Circuit.for_organizer(current_organizer).find params[:id]
    end

    def create
      @circuit = Circuit.create!(
        circuit_params.merge(event_organizer: current_organizer)
      )
      Circuits::Final::Linked.call(@circuit, by: current_user)

      redirect_to [:organizer, @circuit], notice: t("flash.notice.circuit_created")
    rescue ActiveRecord::RecordInvalid => e
      @circuit = Circuit.new(circuit_params.merge(event_organizer: current_organizer))
      @circuit.errors.add(:base, e.message)
      refuse :new
    end

    def update
      @circuit = Circuit.for_organizer(current_organizer).find(params[:id])
      @circuit.attributes = circuit_params

      if @circuit.save
        Circuits::Final::Linked.call(@circuit, by: current_user)
        redirect_to organizer_circuit_path(@circuit, tab: "settings"), notice: t("flash.notice.circuit_updated")
      else
        refuse :edit
      end
    end

    # The Points card: the organizer's rules (Circuits::Rules), or the cEDH PT defaults back with reset=1. The
    # standings are rebuilt with them at once.
    def points
      @circuit = Circuit.for_organizer(current_organizer).find(params[:id])
      @circuit.points_rules = params[:reset].present? ? Circuits::Rules::DEFAULT : submitted_rules
      return refuse_rules unless @circuit.save

      rules_changed!(t(".saved"), tab: "points", rules: @circuit.points_rules)
    end

    # A finished event of the circuit whose final table split by agreement (or not, again).
    def split
      @circuit = Circuit.for_organizer(current_organizer).find(params[:id])
      event = @circuit.events.find(params.expect(:event_id))
      event.update_column(:split_final, params[:split] == "1") # rubocop:disable Rails/SkipsModelValidations -- a flag
      rules_changed!(t("organizer.circuits.points.split_saved"), event: event, split_final: event.split_final)
    end

    # Another organizer's event that joined through an approved request, taken out again (its standings rebuild through
    # Event#rebuild_circuit_standings when it is finished). The owner's own events leave from their own form.
    def remove_event
      event = guest_event
      event.update!(circuit: nil)
      Audit.record("circuit_event_removed", actor: current_user, subject: event, circuit_id: @circuit.id)
      redirect_to organizer_circuit_path(@circuit), notice: t("organizer.circuit_requests.removed", event: event.name)
    end

    private

    # The form's buttons are in the modal layouts' footer.
    def refuse(form) = render(form, status: :unprocessable_entity, layout: modal_layout)

    def circuit_params
      fields = params.expect(circuit: %i[name description banner accepts_requests starts_on ends_on
                                         ending final_spots final_event_id])
      # Back to the standings: the final's link and places go (the tournament keeps its own settings).
      fields.merge(fields[:ending] == "standings" ? { final_event_id: nil, final_spots: nil } : {})
    end

    def find_for_show
      Circuit.for_organizer(current_organizer).preload(
        { events: [:rounds, { event_organizer: :user }, { cover_attachment: :blob }] },
        :leagues, :final_event, { event_organizer: :user }, { banner_attachment: :blob },
        tournaments: [:rounds, { cover_attachment: :blob }],
        circuit_standings: { player: { user: { avatar_attachment: :blob } } }
      ).find(params[:id])
    end

    # The show page's lists. Other organizers' events joined through a request and are managed by their own organizer.
    def load_show_lists
      @guest_events = @circuit.events.reject { |event| event.event_organizer_id == @circuit.event_organizer_id }
      @requests = @circuit.circuit_requests.pending.includes(event: { event_organizer: :user }).order(:created_at)
      @addable_events = @circuit.addable_events(current_organizer).includes(:circuit).order(start_time: :desc)
      @final_list = Circuits::FinalList.new(@circuit) if @circuit.final? && @circuit.final_event
    end

    def load_players_counts
      Event.load_players_counts(@circuit.events + @requests.map(&:event))
    end

    # On a phone the page shows one section at a time (CircuitDeskHelper): Events, unless the address asks for another.
    def desk_tab
      tabs = CircuitDeskHelper::CIRCUIT_TAB_ICONS.keys - (@final_list ? [] : ["final"])
      tabs.include?(params[:tab]) ? params[:tab] : "events"
    end

    def guest_event
      @circuit = Circuit.for_organizer(current_organizer).find(params[:id])
      @circuit.events.where.not(event_organizer: current_organizer).find(params.expect(:event_id))
    end

    def rules_changed!(notice, tab: nil, event: nil, **data)
      Circuits::RebuildStandings.call(@circuit)
      Audit.record("circuit_rules_changed", event: event, circuit_id: @circuit.id, **data)
      redirect_to organizer_circuit_path(@circuit, tab: tab), notice: notice
    end

    # The refused rules stay in the form, with the page around them.
    def refuse_rules
      refused = @circuit.points_rules
      @circuit = find_for_show
      @circuit.points_rules = refused
      @circuit.validate
      load_show_lists
      load_players_counts
      @tab = "points"
      render :show, status: :unprocessable_content
    end

    # The form posts both the tiers and the fixed table; the mode picks which becomes the rules' tiers. Valid rules
    # are stored normalised (whole numbers); refused ones as typed, for the form.
    def submitted_rules
      raw = rules_params
      tiers = raw["mode"] == "fixed" ? [raw["fixed_tier"].to_h] : Array(raw["tiers"]).map(&:to_h)
      submitted = raw.except("fixed_tier").merge("tiers" => tiers)
      rules = Circuits::Rules.new(submitted)
      rules.valid? ? rules.to_h : submitted
    end

    def rules_params
      fields = [:mode, :participation, :best_results, :split_final,
                { tiers: [TIER_FIELDS], fixed_tier: TIER_FIELDS }]
      params.expect(circuit: [{ points_rules: fields }])[:points_rules].to_h
    end
  end
end
