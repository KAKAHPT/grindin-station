# frozen_string_literal: true

# A player the organizer took out of a circuit's final list (Circuits::Final::Remove): the next player in the
# standings takes the seat. Put back deletes it.
class CircuitFinalRemoval < ApplicationRecord
  belongs_to :circuit
  belongs_to :player
  belongs_to :removed_by, class_name: "User", optional: true

  validates :player_id, uniqueness: { scope: :circuit_id }
end
