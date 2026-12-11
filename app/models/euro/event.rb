# frozen_string_literal: true

module Euro
  # A tournament asked into the circuit. It climbs regional TO → country TO → Final TO; accepted, it holds its
  # tickets. A tournament has one live request at a time; declined and withdrawn ones stay as history.
  class Event < ApplicationRecord
    STATES = %w[with_country with_final accepted sent_back declined withdrawn].freeze
    LIVE = %w[with_country with_final accepted sent_back].freeze
    PENDING = %w[with_country with_final sent_back].freeze

    belongs_to :event, class_name: "::Event"
    belongs_to :role
    belongs_to :decided_by, class_name: "User", optional: true
    has_many :messages, as: :subject, class_name: "Euro::Message", dependent: :destroy
    has_many :player_tickets, class_name: "Euro::Ticket", foreign_key: :euro_event_id, inverse_of: :euro_event,
                              dependent: :destroy
    has_many :ticket_requests, class_name: "Euro::TicketRequest", foreign_key: :euro_event_id,
                               inverse_of: :euro_event, dependent: :destroy

    scope :live, -> { where(state: LIVE) }
    scope :pending, -> { where(state: PENDING) }
    scope :accepted, -> { where(state: "accepted") }
    # Still part of the championship: live, and its tournament not canceled.
    scope :in_circuit, lambda {
      live.joins(:event).where.not(events: { state: ::Tournament.states.fetch("canceled") })
    }

    validates :state, inclusion: { in: STATES }
    validates :country, format: { with: /\A[A-Z]{2}\z/ }
    validates :tickets_asked, numericality: { only_integer: true, greater_than: 0 }
    # A released ticket leaves its event, so an event may end with none.
    validates :tickets, numericality: { only_integer: true, greater_than_or_equal_to: 0 }

    STATES.each { |name| define_method(:"#{name}?") { state == name } }

    def pending? = PENDING.include?(state)
    def tournament_gone? = event.nil? || event.canceled?

    # Who has to answer it now: the country TO's role, :final, the submitter's role (sent back), or nil.
    def holder
      case state
      when "with_country" then role.parent
      when "with_final" then :final
      when "sent_back" then role
      end
    end

    # The tickets it takes from its organizer's share: all of them, or only those already won once its tournament
    # is canceled.
    def tickets_held = tournament_gone? ? [tickets_given, tickets].min : tickets

    # Tickets already given to players: the ones waiting for approval and the approved ones.
    def tickets_given = player_tickets.live.count
    def tickets_to_give = [tickets - tickets_given, 0].max
  end
end
