# frozen_string_literal: true

module Euro
  # The public page's figures: the Final's seats, the players qualified, the tickets still to win and the events.
  class Figures
    def initialize(championship, circuit = Circuit.new)
      @championship = championship
      @circuit = circuit
    end

    delegate :seats, to: :@championship
    def qualified = @qualified ||= Ticket.approved.count
    def to_win = seats - qualified
    def events_count = @circuit.events.size
    def events_to_come = @circuit.to_come.size
  end
end
