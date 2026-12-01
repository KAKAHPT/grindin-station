# frozen_string_literal: true

class Current < ActiveSupport::CurrentAttributes
  attribute :session, :ip_address, :request_id, :request_path
  # Admin → Modules switches, read once per request (Features).
  attribute :feature_switches
  delegate :user, to: :session, allow_nil: true
end
