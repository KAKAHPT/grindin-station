# frozen_string_literal: true

# A phone with notices turned on, and the site's key (Push).
module PushDevices
  include EnvHelper

  # The key and a browser's keys from RFC 8291, section 5.
  VAPID = "yfWPiYE-n46HLnH0KqZOF1fJJU3MYrct3AELtAQ-oRw"
  P256DH = "BCVxsr7N_eNgVRqvHtD0zTZsEc6-VV-JvLexhqUzORcxaOzi6-AYWXvTBHm4bjyPjs7Vd8pZGH6SRpkNtoIAiw4"
  AUTH = "BTBZMqHH6r4Tts7J_aSIgg"

  def with_push(&block) = with_env("VAPID_PRIVATE_KEY" => VAPID, &block)

  def push_address(name = SecureRandom.hex(8)) = "https://fcm.googleapis.com/fcm/send/#{name}"

  def push_device_of(user, endpoint: push_address, locale: "en")
    PushSubscription.create!(user: user, endpoint: endpoint, p256dh: P256DH, auth: AUTH, locale: locale)
  end
end
