# frozen_string_literal: true

module Euro
  # A qualified player cannot go: the TO who organized the tournament asks to replace them with another player of
  # its final standings, or to release the ticket. It climbs the chain like every request; the Final TO decides.
  class TicketChange < ApplicationRecord
    include Climbing

    STATES = %w[with_country with_final accepted declined sent_back withdrawn].freeze
    KINDS = %w[replace release].freeze

    belongs_to :ticket
    belongs_to :new_participant, class_name: "::EventParticipant", optional: true
    belongs_to :new_ticket, class_name: "Euro::Ticket", optional: true

    validates :kind, inclusion: { in: KINDS }

    delegate :euro_event, :event, to: :ticket

    def replace? = kind == "replace"
  end
end
