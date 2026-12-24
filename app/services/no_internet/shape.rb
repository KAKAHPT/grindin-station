# frozen_string_literal: true

module NoInternet
  # Reads what a computer sent: exactly the keys expected, each of its kind, never more. Anything else is Invalid.
  module Shape
    class Invalid < StandardError; end

    UUID = /\A[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}\z/
    CODE = /\A[0-9a-f]{64}\z/ # a SHA-256

    private

    def fail!(what) = raise(Invalid, what)

    # A hash with all of these keys, and none but these and the optional ones.
    def keys!(value, required, optional = [], what: "keys")
      fail!(what) unless value.is_a?(Hash) && (required - value.keys).empty?
      fail!(what) unless (value.keys - required - optional).empty?

      value
    end

    def list!(value, max, what) = value.is_a?(Array) && value.size <= max ? value : fail!(what)
    def uuid!(value, what) = value.is_a?(String) && value.match?(UUID) ? value : fail!(what)
    def code!(value, what) = value.is_a?(String) && value.match?(CODE) ? value : fail!(what)
    def whole!(value, range, what) = value.is_a?(Integer) && range.cover?(value) ? value : fail!(what)
    def bool!(value, what) = [true, false].include?(value) ? value : fail!(what)
    def one_of!(value, allowed, what) = allowed.include?(value) ? value : fail!(what)
  end
end
