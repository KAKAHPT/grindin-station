# frozen_string_literal: true

module StreamKit
  # Sign in with the phone (Google does not allow its sign-in inside OBS): the dock asks for a code and keeps a secret;
  # the person types the code on their phone, signed in there, and says yes; the dock, showing its secret, gets its
  # session once. As RFC 8628. Only digests are kept.
  class Pairing < ApplicationRecord
    LIFETIME = 10.minutes
    # No vowels (no words) and nothing that looks like something else.
    LETTERS = %w[B C D F G H J K L M N P Q R S T V W X Z].freeze
    CODE_LENGTH = 8

    belongs_to :user, optional: true

    scope :waiting, -> { where(answered_at: nil, expires_at: Time.current..) }

    # @return [Array(StreamKit::Pairing, String, String)] the row, the code to show and the dock's secret
    def self.start!(device: nil)
      where(expires_at: ...Time.current).delete_all
      code = Array.new(CODE_LENGTH) { LETTERS.sample(random: SecureRandom) }.join
      secret = SecureRandom.hex(32)
      row = create!(code_digest: StreamKit.digest(code), secret_digest: StreamKit.digest(secret), device: device,
                    expires_at: LIFETIME.from_now)
      [row, code, secret]
    end

    # The code as typed: small letters, spaces and dashes do not matter.
    def self.waiting_for(typed)
      code = typed.to_s.upcase.gsub(/[^A-Z]/, "")
      waiting.find_by(code_digest: StreamKit.digest(code)) if code.length == CODE_LENGTH
    end

    # "KRQM TWXD"
    def self.show(code) = code.scan(/.{4}/).join(" ")

    def answer!(user) = with_lock { answered_at.nil? && update!(user: user, answered_at: Time.current) }

    # The dock's question: :waiting, :gone (no answer in time, or "it is not mine"), or the user, once.
    def self.collect(secret)
      row = find_by(secret_digest: StreamKit.digest(secret))
      return :gone if row.nil? || row.expires_at.past?
      return :waiting if row.answered_at.nil?

      row.destroy!
      row.user || :gone
    end
  end
end
