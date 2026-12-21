# frozen_string_literal: true

# A league player suspended from opening or joining tables until a time, with the reason they see (owner,
# 2026-12-21). Nothing to fill: every existing player is not suspended.
class AddSuspensionToEventParticipants < ActiveRecord::Migration[8.1]
  def change
    add_column :event_participants, :suspended_until, :datetime
    add_column :event_participants, :suspension_reason, :string, limit: 300
  end
end
