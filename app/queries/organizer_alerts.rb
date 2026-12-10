# frozen_string_literal: true

# Alerts on top of Organizer mode (owner, 2026-12-10): a user's unread notices about the events they run, the ones
# waiting for a decision first, then the newest; `count` is all of them, `list` the few shown.
class OrganizerAlerts
  URGENT_KINDS = %w[judge_call table_contested circuit_request_received league_cancel_requested
                    league_correction_requested].freeze
  KINDS = (URGENT_KINDS + %w[league_table_stale]).freeze
  SHOWN = 5

  attr_reader :list, :count

  # The kinds a user sees: all of them unless unticked in Organizer mode → Settings.
  def self.kinds_for(user) = KINDS - user.organizer_alerts_off

  def initialize(user)
    unread = user.notifications.unread.where(kind: self.class.kinds_for(user))
    @count = unread.count
    latest = unread.preload(subject: :event).order(created_at: :desc).limit(50).to_a
    urgent, rest = latest.partition { |alert| urgent?(alert) }
    @list = (urgent + rest).first(SHOWN)
  end

  def urgent?(alert) = alert.kind.in?(URGENT_KINDS)
end
