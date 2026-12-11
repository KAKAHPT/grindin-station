# frozen_string_literal: true

require "test_helper"

module Euro
  class FiguresTest < ActiveSupport::TestCase
    test "the seats come from the championship; nobody is qualified and no event is in yet" do
      championship = Championship.current
      championship.update!(seats: 400)
      figures = Figures.new(championship)

      assert_equal [400, 0, 400, 0, 0],
                   [figures.seats, figures.qualified, figures.to_win, figures.events_count, figures.events_to_come]
    end
  end
end
