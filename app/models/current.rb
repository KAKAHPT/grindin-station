# frozen_string_literal: true

class Current < ActiveSupport::CurrentAttributes
  attribute :session, :ip_address, :request_id, :request_path
  # Admin → Modules switches, read once per request (Features).
  attribute :feature_switches
  # Whether each participant gets My table on this page, asked once (MyTableHelper).
  attribute :my_table_links
  delegate :user, to: :session, allow_nil: true
end
