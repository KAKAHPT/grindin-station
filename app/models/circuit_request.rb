# frozen_string_literal: true

# Another organizer's event asking to join a circuit open to requests (Circuit#accepts_requests). The circuit's
# owner approves (the event joins and plays under the circuit's points rules) or declines; the event's organizer can
# cancel while it is pending. One pending request per event (partial unique index).
class CircuitRequest < ApplicationRecord
  STATUSES = %w[pending approved declined canceled].freeze

  belongs_to :circuit
  belongs_to :event
  belongs_to :requested_by, class_name: "User"
  belongs_to :decided_by, class_name: "User", optional: true

  validates :status, inclusion: { in: STATUSES }

  scope :pending, -> { where(status: "pending") }

  def pending? = status == "pending"

  # The request first (Event#circuit_of_the_same_organizer accepts an approved one), then the event joins.
  def approve!(by:)
    transaction do
      update!(status: "approved", decided_by: by, decided_at: Time.current)
      event.update!(circuit: circuit)
    end
    Audit.record("circuit_request_approved", actor: by, subject: self, event: event, circuit_id: circuit_id)
    Notify.create_for([requested_by_id], kind: "circuit_request_approved", subject: self)
  end

  def decline!(by:)
    update!(status: "declined", decided_by: by, decided_at: Time.current)
    Audit.record("circuit_request_declined", actor: by, subject: self, event: event, circuit_id: circuit_id)
    Notify.create_for([requested_by_id], kind: "circuit_request_declined", subject: self)
  end

  def cancel!
    update!(status: "canceled", decided_at: Time.current)
  end
end
