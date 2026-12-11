# frozen_string_literal: true

module Euro
  # The public page's figures: the Final's seats, the players qualified, the tickets still to win and the events.
  class Figures
    def initialize(championship, circuit = Circuit.new, qualified = Qualified.new)
      @championship = championship
      @circuit = circuit
      @qualified = qualified
    end

    delegate :seats, to: :@championship
    def qualified = @qualified.total
    def countries = @qualified.by_country.size
    def to_win = [seats - qualified, 0].max
    def events_count = @circuit.events.size
    def events_played = @circuit.played.size
    def events_to_come = @circuit.to_come.size
  end
end
