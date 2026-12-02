# frozen_string_literal: true

# A staff member who turned the bell off for one event's judge calls (the Judge Center still shows them).
class JudgeCallMute < ApplicationRecord
  belongs_to :event
  belongs_to :user

  validates :user_id, uniqueness: { scope: :event_id }
end
