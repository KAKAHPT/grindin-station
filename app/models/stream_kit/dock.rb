# frozen_string_literal: true

module StreamKit
  # One signed-in dock (OBS, or the same page in a browser). Its cookie carries a random token; only the digest is kept.
  # It ends after LIFETIME without use, and with everything that ends the account's own sessions
  # (User#sign_out_everywhere!, a blocked or removed account).
  class Dock < ApplicationRecord
    LIFETIME = 60.days
    # last_seen_at is written at most this often.
    SEEN_EVERY = 1.minute

    belongs_to :user
    belongs_to :kit, class_name: "StreamKit::Kit", optional: true

    # @return [Array(StreamKit::Dock, String)] the dock and the token for its cookie
    def self.open!(user:, device: nil)
      token = SecureRandom.hex(32)
      where(user: user, last_seen_at: ...LIFETIME.ago).delete_all
      [create!(user: user, name: device, token_digest: StreamKit.digest(token), last_seen_at: Time.current), token]
    end

    def self.for_token(token)
      return if token.blank?

      dock = includes(:user).find_by(token_digest: StreamKit.digest(token), last_seen_at: LIFETIME.ago..)
      dock unless dock.nil? || dock.user.blocked? || dock.user.anonymized? || !dock.user.confirmed?
    end

    def seen!
      update_columns(last_seen_at: Time.current) if last_seen_at < SEEN_EVERY.ago # rubocop:disable Rails/SkipsModelValidations
    end

    # "OBS on Windows", "Safari on iPhone": what the list of docks shows.
    def self.device_name(user_agent)
      agent = user_agent.to_s
      system = { "iPhone" => "iPhone", "iPad" => "iPad", "Android" => "Android", "Windows" => "Windows",
                 "Mac OS X" => "Mac", "Linux" => "Linux" }.find { |mark, _| agent.include?(mark) }&.last
      app = { "OBS/" => "OBS", "Edg/" => "Edge", "Firefox/" => "Firefox", "Chrome/" => "Chrome",
              "Safari/" => "Safari" }.find { |mark, _| agent.include?(mark) }&.last
      [app, system].compact.join(" · ").presence
    end
  end
end
