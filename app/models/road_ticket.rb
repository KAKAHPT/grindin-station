# frozen_string_literal: true

# One ticket of a Road to Euro qualifier (Event#road_ticket_count) and the player who holds it. given_by is the
# organizer who picked the holder; nil when Grindin gave it by the final standings (Road::Tickets::AutoGive).
class RoadTicket < ApplicationRecord
  belongs_to :event
  belongs_to :event_participant
  belongs_to :given_by, class_name: "User", optional: true

  validates :number, uniqueness: { scope: :event_id }, numericality: { only_integer: true, greater_than: 0 }
  validates :event_participant_id, uniqueness: { scope: :event_id }
  validate :number_within_count
  validate :holder_plays_in_event

  def given_by_grindin? = given_by_id.nil?

  private

  def number_within_count
    return unless event && number.to_i.positive?

    errors.add(:number, :too_high) if number > event.road_ticket_count.to_i
  end

  def holder_plays_in_event
    return unless event && event_participant

    errors.add(:event_participant, :not_in_event) unless event_participant.event_id == event_id
  end
end
