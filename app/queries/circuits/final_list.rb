# frozen_string_literal: true

module Circuits
  # The seats of a circuit's final (owner, 2026-12-17). From the ranked standings, a player is out when the organizer
  # took them out (CircuitFinalRemoval), when they answered their invitation "I can't go", or when there is no account
  # to invite (a guest, a removed account); the first final_spots players who are not out are the seats. Every seat
  # says where its invitation stands. A few queries for the whole list.
  class FinalList
    Row = Data.define(:place, :standing, :player, :state)
    OUT = %w[no_account removed declined].freeze

    attr_reader :seats, :out, :also_invited

    def initialize(circuit)
      @circuit = circuit
      @final = circuit.final_event if circuit.final?
      @spots = @final ? circuit.final_spots.to_i : 0
      @seats = []
      @out = []
      sort(rows)
    end

    def to_invite = seats.select { |row| row.state == "to_invite" }

    # Every event of the circuit is over (canceled ones left out, at least one played) and the final is set.
    def ready? = @final.present? && event_states.any? && events_left.zero?

    # Event has no state enum of its own: the states come back as the integers Tournament and League share.
    def events_left = event_states.count { |state| state != Tournament.states.fetch("finished") }

    # The final's player limit when it is under the places: the organizer is warned, nothing is refused.
    def room
      limit = @final&.maximum_participants
      limit if limit&.finite? && limit < @spots
    end

    private

    def rows
      return [] unless @final

      standings = @circuit.standings.preload(player: { user: { avatar_attachment: :blob } })
      standings.each_with_index.map do |standing, index|
        Row.new(place: index + 1, standing: standing, player: standing.player, state: state_of(standing.player))
      end
    end

    # Out players are listed down to the last seat; a taken-out one always, so they can be put back.
    def sort(rows)
      below = []
      rows.each do |row|
        if OUT.include?(row.state)
          @out << row if @seats.size < @spots || row.state == "removed"
        else
          (@seats.size < @spots ? @seats : below) << row
        end
      end
      @also_invited = below.select { |row| row.state.in?(%w[invited registered]) }
    end

    # An account that can be invited and sign in: none for a guest, a removed or a blocked account.
    def usable?(user) = user.present? && !user.anonymized? && !user.blocked?

    def state_of(player)
      return "registered" if registered.include?(player.id)
      return "no_account" unless usable?(player.user)
      return "removed" if removed.include?(player.id)

      invitation = invitations[player.user_id]
      return "to_invite" unless invitation

      invitation.declined? ? "declined" : "invited"
    end

    def registered
      @registered ||= @final.event_participants.playing.where.not(player_id: nil).pluck(:player_id).to_set
    end

    def removed = @removed ||= @circuit.final_removals.pluck(:player_id).to_set
    def invitations = @invitations ||= @final.event_invitations.index_by(&:user_id)

    def event_states
      @event_states ||= @circuit.events.shown_in(@circuit)
        .where.not(state: Tournament.states.fetch("canceled")).pluck(:state)
    end
  end
end
