# frozen_string_literal: true

module Euro
  module Tickets
    # A number of tickets as typed: a whole number from `least` to 9999, or Euro::Refused :bad_number.
    module Amount
      MOST = 9999

      def self.read(value, least: 0)
        number = Integer(value.to_s.strip, 10, exception: false)
        raise Refused, :bad_number unless number&.between?(least, MOST)

        number
      end
    end
  end
end
