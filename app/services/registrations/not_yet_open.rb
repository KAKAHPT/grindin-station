# frozen_string_literal: true

module Registrations
  # Registration refused: the event opens registration at a time still to come (Event#registration_waiting?).
  class NotYetOpen < StandardError; end
end
