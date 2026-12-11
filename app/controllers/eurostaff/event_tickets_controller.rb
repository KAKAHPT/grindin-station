# frozen_string_literal: true

module Eurostaff
  # The tickets of one circuit event. Its own TO gives them to players of the final standings and closes the
  # ones left over; the Final TO may lower an accepted event's tickets. Rules in Euro::Tickets::*.
  class EventTicketsController < BaseController
    before_action :set_entry

    def show
      return not_found unless Euro::Chain.acts_for?(access, @entry) && @entry.event

      load_standings
      @tickets = @entry.player_tickets.includes(player: :user, messages: :author).order(:created_at).to_a
      @left = @entry.tickets_to_give
    end

    def create
      given = Euro::Tickets::Give.call(by: access, euro_event: @entry, participant_ids: params[:participant_ids])
      redirect_to eurostaff_event_give_path(@entry), notice: t("eurostaff.give.done.given", count: given.size)
    end

    def close
      Euro::Tickets::Close.call(by: access, euro_event: @entry)
      redirect_to eurostaff_event_give_path(@entry), notice: t("eurostaff.give.done.closed")
    end

    def lower
      Euro::Tickets::Lower.call(by: access, euro_event: @entry, tickets: params.expect(entry: [:tickets])[:tickets])
      redirect_to eurostaff_events_path, notice: t("eurostaff.events.done.lowered", event: @entry.event&.name)
    end

    private

    def load_standings
      @standings = Euro::Chain.placed(@entry).includes(player: :user).order(:final_position).to_a
      @held = Euro::Ticket.live.where(player_id: @standings.map(&:player_id)).index_by(&:player_id)
    end

    def set_entry = @entry = visible_events.accepted.find(params.expect(:id))

    def refused_path
      action_name == "lower" || @entry.nil? ? eurostaff_events_path : eurostaff_event_give_path(@entry)
    end
  end
end
