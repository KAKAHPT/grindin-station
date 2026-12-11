# frozen_string_literal: true

module Euro
  # The public page's figures. In this phase only the seats are real: events and tickets arrive with their phases
  # and fill the others without changing these names.
  class Figures
    def initialize(championship)
      @championship = championship
    end

    delegate :seats, to: :@championship
    def qualified = 0
    def to_win = seats - qualified
    def events_count = 0
    def events_to_come = 0
  end
end
