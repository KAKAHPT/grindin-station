# frozen_string_literal: true

module Euro
  # A place at the Final won at a circuit event. The event's TO gives it to a player of the final standings, the
  # Final TO approves it (or sends it back, which frees it), then marks it paid. A player holds one live ticket.
  class Ticket < ApplicationRecord
    STATES = %w[given approved sent_back replaced released].freeze
    LIVE = %w[given approved].freeze

    belongs_to :euro_event, class_name: "Euro::Event"
    belongs_to :player, class_name: "::Player"
    belongs_to :event_participant, class_name: "::EventParticipant", optional: true
    belongs_to :given_by, class_name: "User", optional: true
    belongs_to :approved_by, class_name: "User", optional: true
    belongs_to :paid_by, class_name: "User", optional: true
    has_many :messages, as: :subject, class_name: "Euro::Message", dependent: :destroy
    has_many :changes_asked, class_name: "Euro::TicketChange", dependent: :destroy

    scope :live, -> { where(state: LIVE) }
    scope :given, -> { where(state: "given") }
    scope :approved, -> { where(state: "approved") }
    scope :unpaid, -> { approved.where(paid_at: nil) }

    validates :state, inclusion: { in: STATES }

    delegate :event, to: :euro_event
    delegate :name, to: :player

    STATES.each { |name| define_method(:"#{name}?") { state == name } }

    def live? = LIVE.include?(state)
    def paid? = paid_at.present?
    # A request to replace or release it is on its way: the money is not touched meanwhile.
    def frozen_by_change? = changes_asked.open.exists?
  end
end
