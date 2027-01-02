# frozen_string_literal: true

module Organizer
  class OrganizerController < ApplicationController # rubocop:disable Metrics/ClassLength
    include AdminLook

    # Fail closed: an action runs only if a macro below declared how it is authorized.
    class_attribute :authorization_rules, instance_accessor: false, default: []

    before_action :authorize_user!
    before_action :refuse_admin_changes
    before_action :require_declared_action!
    before_action :use_event_zone
    before_action :refuse_while_held
    helper_method :staff_role

    # Here (#refuse_while_held), or once the step waited for the event (NoInternet.refuse_held!): it was not taken.
    rescue_from(NoInternet::Held) { redirect_back_or_to organizer_root_path, alert: t("no_internet.held.staff") }

    class << self
      # Lets only these event roles through, e.g. `allow_roles :organizer, :judge, only: :show`.
      def allow_roles(*roles, **)
        declare_authorized(**)
        before_action(-> { require_role(*roles) }, **)
      end

      def require_owner(**)
        declare_authorized(**)
        before_action(:require_owner!, **)
      end

      def require_organizer(**)
        declare_authorized(**)
        before_action(:require_organizer!, **)
      end

      # Open to anyone let in by authorize_user! (each action scopes its own data).
      def public_actions(*actions)
        declare_authorized(only: actions)
      end

      def action_declared?(action)
        authorization_rules.any? do |only, except|
          (only.nil? || only.include?(action)) && except.exclude?(action)
        end
      end

      private

      def declare_authorized(only: nil, except: nil)
        self.authorization_rules += [[only && Array(only).map(&:to_s), Array(except).map(&:to_s)]]
      end
    end

    # Owns events or works one as staff, or a site admin looking at one; everything else is checked per event.
    def authorize_user!
      redirect_to root_url, alert: t("flash.alert.not_allowed") unless current_user.staff? || admin_look?
    end

    def require_declared_action!
      return if self.class.action_declared?(action_name)

      redirect_to organizer_root_url, alert: t("flash.alert.not_allowed")
    end

    def require_role(*roles)
      return if roles.map(&:to_s).include?(staff_role)

      redirect_to organizer_root_url, alert: t("flash.alert.not_allowed")
    end

    # The event's owner only (not a staff organizer), while not suspended.
    def require_owner!
      return if admin_look?
      return if role_event && current_user.organizer? && role_event.event_organizer_id == current_organizer.id

      redirect_to organizer_root_url, alert: t("flash.alert.not_allowed")
    end

    # Has an EventOrganizer of their own (creates events, circuits, leagues).
    def require_organizer!
      redirect_to organizer_root_url, alert: t("flash.alert.not_allowed") unless current_user.organizer?
    end

    def staff_role(event = role_event)
      return "organizer" if event && admin_look? && event.id == role_event.id

      event && current_user.staff_role_for(event)
    end

    def current_organizer
      current_user.event_organizer
    end

    # The event form's Circuit field, taken out of the attributes: it is applied once the event is saved
    # (#apply_circuit_choice). nil when the form did not send it.
    def take_circuit_choice(attributes)
      attributes.delete(:circuit_id).to_s if attributes.key?(:circuit_id)
    end

    # Circuits::Join: an own circuit joins, another organizer's open circuit gets a request (the event stays out until
    # its owner approves), a closed one is refused. Called after the redirect, so its flash is the one shown.
    def apply_circuit_choice(event, choice)
      return if choice.nil? || !Features.on?(:circuits)

      case Circuits::Join.call(event, choice, by: current_user)
      when :requested then flash.now[:notice] = t("flash.notice.circuit_requested", circuit: Circuit.find(choice).name)
      when :refused then flash.now[:alert] = t("flash.alert.circuit_refused")
      end
    end

    # One of the viewer's own circuits by id, or nil (blank, unknown, another organizer's, or circuits paused).
    def own_circuit(id)
      return if id.blank? || !Features.on?(:circuits) || current_organizer.nil?

      current_organizer.circuits.find_by(id: id)
    end

    # The tournament or league of a nested organizer address (path parameters only), among the events the viewer
    # staffs.
    def staffed_event
      path = request.path_parameters
      scope = path[:league_id] ? League : Tournament
      within_reach(scope).find(path[:league_id] || path[:tournament_id])
    end

    # Marks or unmarks a staff row as the event's head judge (judge profile, 2026-12-09), audited; the flash to
    # redirect with (Staff tabs of tournaments and leagues).
    def mark_head_judge(staff, event, on)
      return { alert: staff.errors.full_messages.to_sentence } unless staff.mark_head_judge!(on)

      Audit.record("head_judge_marked", subject: staff, event: event, user_id: staff.user_id, on: on)
      key = on ? "organizer.staff.head_judge_marked" : "organizer.staff.head_judge_cleared"
      { notice: t(key, name: staff.user.name) }
    end

    # The tournament the address itself names, the same one #role_event reads.
    def path_tournament_id = request.path_parameters[:tournament_id]

    private

    # A form that failed comes back inside the dialog when the dialog's frame asked for it, as a whole page otherwise
    # (the "modal" layout alone is a fragment: no <head>, no stylesheet).
    def modal_layout
      turbo_frame_request_id == "modal" ? "modal" : "modal_page"
    end

    def role_event
      return @role_event if defined?(@role_event)

      # Path parameters only: a query or body tournament_id must not pick the event checked.
      path = request.path_parameters
      id = path[:tournament_id] || path[:league_id] || path[:id]
      @role_event = id && Event.find_by(id: id)
    end

    # A computer is running the event without internet: its pages open, nothing on them changes it (NoInternet::Hold).
    # Somebody who is not of its staff is refused by the role checks that follow.
    def refuse_while_held
      raise NoInternet::Held if role_event&.no_internet_held? && staff_role && !(request.get? || request.head?)
    end

    # The hours of an event's organizer pages (check-ins, calls, sheets) are its own place's.
    def use_event_zone
      Time.zone = role_event.local_zone if role_event
    end
  end
end
