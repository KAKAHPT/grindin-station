# frozen_string_literal: true

module Organizers
  class Community
    # A month's players drawn as small squares: each stands for 4 players, or 8, 12… so that no month needs more than
    # MOST of them.
    module Squares
      STEP = 4
      MOST = 18

      extend self

      # How many players a square stands for when the fullest month has this many.
      def scale(fullest) = [fullest.fdiv(STEP * MOST).ceil, 1].max * STEP

      # [squares, those of a first time] of a month. A few players of either kind still get a square of their own while
      # there is more than one.
      def of(players, first_time, scale)
        squares = players.fdiv(scale).ceil
        return [squares, squares] if players == first_time

        fewest, most = squares > 1 ? [first_time.clamp(0, 1), squares - 1] : [0, 1]
        [squares, first_time.fdiv(scale).round.clamp(fewest, most)]
      end
    end
  end
end
