# frozen_string_literal: true

# A line of What happened (Organizer mode's dashboard) cleared by its X, or the whole list by Dismiss all (key ALL).
# The list shows only what happened after the latest dismissal of a line's key (OrganizerActivity). Owner, 2026-12-13.
class ActivityDismissal < ApplicationRecord
  ALL = "all"

  belongs_to :user

  # Written again on a second X (the time moves on); rows older than the list's window are cleared meanwhile, except
  # the admin Overview's lines (Admin::Waiting), which stay put away until something newer waits.
  def self.dismiss!(user, key, now: Time.current)
    transaction do
      where(user: user, dismissed_at: ...(now - OrganizerActivity::WINDOW))
        .where.not("key LIKE ?", "#{Admin::Waiting::DISMISSAL_PREFIX}%").delete_all
      upsert({ user_id: user.id, key: key, dismissed_at: now, created_at: now, updated_at: now }, # rubocop:disable Rails/SkipsModelValidations
             unique_by: %i[user_id key])
    end
  end

  # The viewer's dismissals still inside the window, by key.
  def self.times_for(user, since)
    where(user: user, dismissed_at: since..).pluck(:key, :dismissed_at).to_h
  end
end
