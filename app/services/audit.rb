# frozen_string_literal: true

# Writes the audit log. Never blocks the audited action: a failed insert is logged and answers nil.
# An unknown action is a programming error, so it raises outside production. The savepoint keeps a failed
# insert from aborting a caller's open transaction (ConnectIdentity, Results::Apply under a pod lock).
module Audit
  # A text somebody typed is cut to this, so no request can fill the disk through the log.
  MAX_TEXT = 500

  def self.record(action, actor: Current.user, subject: nil, event: nil, **data)
    AuditEvent.transaction(requires_new: true) do
      AuditEvent.create!(action: action.to_s, actor_user: actor, subject: subject, event: event,
                         ip: Current.ip_address, request_id: Current.request_id, data: shortened(data))
    end
  rescue ActiveRecord::RecordInvalid => e
    raise ArgumentError, e.message if e.record.errors.include?(:action) && !Rails.env.production?

    failed(action, e)
  rescue StandardError => e
    failed(action, e)
  end

  def self.shortened(data) = data.transform_values { |value| value.is_a?(String) ? value.first(MAX_TEXT) : value }

  def self.failed(action, error)
    Rails.logger.error("Audit.record #{action} failed: #{error.class}: #{error.message}")
    nil
  end
  private_class_method :shortened, :failed
end
