# frozen_string_literal: true

# A circuit a person keeps, seen by them alone: it stands on the Saved tab of /my-events and the bell tells them of
# each event that comes into it (Circuits::NewEvent).
class SavedCircuit < ApplicationRecord
  belongs_to :user
  belongs_to :circuit

  validates :circuit_id, uniqueness: { scope: :user_id }
end
