# frozen_string_literal: true

class Current < ActiveSupport::CurrentAttributes
  attribute :session, :ip_address, :request_id, :request_path
  # Admin → Modules switches, read once per request (Features).
  attribute :feature_switches
  # Which formats count for the metagame and the leaderboards, read once per request (FormatCounts).
  attribute :format_counts
  # Admin Euro's permission switches, read once per request (Euro::Permissions).
  attribute :euro_permissions
  # Whether each participant gets My table on this page, asked once (MyTableHelper).
  attribute :my_table_links
  # Each event's player-name mode and its players' Discord names, read once (PlayerNames).
  attribute :player_names
  # How many marks the page has drawn, so each names its own gradients (LogoHelper).
  attribute :marks_drawn
  delegate :user, to: :session, allow_nil: true
end
