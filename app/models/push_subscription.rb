# frozen_string_literal: true

# One device a person gets phone notices on (Push): the address and keys its browser gave. Known again by the signed
# cookie push_device, not by the session, which ends every 30 days while the notices go on.
class PushSubscription < ApplicationRecord
  MAX_PER_USER = 10
  # The first one found in the browser's name; an iPhone's also says Mac.
  DEVICES = %w[iPhone iPad Android Mac Windows Linux].freeze

  belongs_to :user

  validates :endpoint, length: { maximum: 1000 }
  validates :locale, inclusion: { in: ->(_) { I18n.available_locales.map(&:to_s) } }
  validate { errors.add(:endpoint, :invalid) unless Push.endpoint(endpoint) }
  validate { errors.add(:p256dh, :invalid) unless Push::Encryption.receiver?(Push.decode(p256dh)) }
  validate { errors.add(:auth, :invalid) unless Push.decode(auth).bytesize == 16 }

  # Turned on: the device as this person's, whoever had it before; only their newest devices are kept.
  def self.register(user:, endpoint:, user_agent:, **keys)
    attempts ||= 0
    row = find_or_initialize_by(endpoint: endpoint.to_s)
    row.update!(user: user, device: DEVICES.find { |name| user_agent.to_s.include?(name) }, **keys)
    user.push_subscriptions.order(updated_at: :desc).offset(MAX_PER_USER).destroy_all
    row
  rescue ActiveRecord::RecordNotUnique
    (attempts += 1) < 2 ? retry : raise
  end
end
