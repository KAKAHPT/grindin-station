# frozen_string_literal: true

module Circuits
  # After an event of the circuit finishes (again): rebuild the whole circuit's standings from its rules.
  class UpdateStandingsJob < ApplicationJob
    queue_as :default

    def perform(circuit, _event = nil)
      Circuits::RebuildStandings.call(circuit)
    end
  end
end
