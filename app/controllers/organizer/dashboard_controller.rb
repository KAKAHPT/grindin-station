# frozen_string_literal: true

module Organizer
  # Organizer mode's entrance, owner's option A of the TopDeck-like panel (2026-12-16): a slim head (logo, name, place
  # and counts; List · Calendar · Week and Create at its right), one bar with two halves (Needs you · What happened,
  # each opening its list under it), then every event still to come in one table (search, State, Type, Date, Archived,
  # Export, Columns; rows on a phone), the finished ones behind Archived, and the organizer's circuits.
  class DashboardController < OrganizerController
    public_actions :show, :export

    # How many events the table holds: those still to come, and the newest finished or canceled ones behind Archived.
    UPCOMING = 100
    ARCHIVED = 50
    # finished and canceled carry the same integers in Tournament's and League's state enums, so one query covers both.
    DONE_STATES = Tournament.states.values_at("finished", "canceled").freeze

    def show
      load_table
      @alerts = OrganizerAlerts.new(current_user) if current_user.organizer_alerts
      @activity = OrganizerActivity.new(current_user)
      @road_cards = Features.on?(:road) ? Road::Due.for(current_user) : []
      load_circuits
    end

    # Export: every event the viewer runs or works, as a CSV (names, dates, places, players, states; nobody's e-mail).
    def export
      list = events.order(:start_time, :name).to_a
      enrolled, waiting = player_counts(list)
      Audit.record("data_exported", kind: "dashboard_events")
      send_data Exports::DashboardEvents.new(list, enrolled: enrolled, waiting: waiting).csv,
                filename: "grindin-events-#{Time.zone.today.iso8601}.csv", type: "text/csv"
    end

    private

    # The table: the events still to come, then the newest finished or canceled ones (Archived) and how many there are.
    def load_table
      @upcoming = events.where.not(state: DONE_STATES).order(:start_time, :name).limit(UPCOMING).to_a
      done = events.where(state: DONE_STATES)
      @archived_count = done.count
      @archived = done.order(start_time: :desc, name: :asc).limit(ARCHIVED).to_a
      Event.load_latest_published_round_numbers(@upcoming)
      @enrolled, @waiting = player_counts(@upcoming + @archived)
    end

    # Players entered per event (waiting list and drops left out) and those waiting, one query each for the whole list.
    def player_counts(list)
      ids = list.map(&:id)
      [EventParticipant.enrolled.where(event_id: ids).group(:event_id).count,
       EventParticipant.where(event_id: ids, waitlisted: true).group(:event_id).count]
    end

    # Tournaments (and leagues while the module is on) the viewer runs or works.
    def events
      kinds = ["Tournament"]
      kinds << "League" if Features.on?(:leagues)
      Event.where(type: kinds).staffed_by(current_user)
    end

    # The organizer's circuits (circuits belong to an organizer; staff who organize nothing have none), each with its
    # events and the different players entered across them.
    def load_circuits
      organizer = current_user.event_organizer
      return @circuits = [] unless Features.on?(:circuits) && organizer

      @circuits = Circuit.for_organizer(organizer).preload(:events).order(:name).to_a
      in_circuits = Event.where(circuit_id: @circuits.map(&:id))
      @circuit_players = Circuit.card_figures(in_circuits)[:players]
    end
  end
end
