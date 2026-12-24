# frozen_string_literal: true

module NoInternet
  # The list of what the organizer did without internet, as the computer sent it. Only the actions of Actions, each
  # with its own fields; whether the tournament allows them is the site's own services' word, later (SiteActions).
  class Log
    include Actions

    VERSION = 1
    # A computer whose clock is years wrong still brings its tournament back: its times are corrected.
    MAX_CLOCK = 100.years.in_milliseconds
    KEYS = %w[version log_id event_id laptop engine base clock actions end].freeze

    attr_reader :data

    def initialize(data, event_id:)
      @data = keys!(data, KEYS, what: "log")
      @event_id = event_id
      header!
      list!(actions, MAX_ACTIONS, "actions").each.with_index(1) { |action, number| entry!(action, number) }
      fail!("end") unless data["end"] == fingerprints.last
    end

    def id = data["log_id"]
    def actions = data["actions"]
    def base = data["base"]
    def end = data["end"]
    delegate :size, to: :actions

    # The tournament's code before the first action and after each one.
    def fingerprints = @fingerprints ||= [base, *actions.pluck("fingerprint")]

    # The same list sent again, whatever the clock said that time.
    def digest = Digest::SHA256.hexdigest(JSON.generate([base, actions]))

    # When each action happened by the site's clock: never in the future, never before the one above it.
    def times(from:)
      latest = Time.current
      actions.map { |action| from = (time(action) + (data["clock"] / 1000.0)).clamp([from, latest].min, latest) }
    end

    private

    def header! # rubocop:disable Metrics/AbcSize -- one line per field
      one_of!(data["version"], [VERSION], "version")
      %w[log_id event_id laptop].each { |key| uuid!(data[key], key) }
      fail!("event_id") unless data["event_id"] == @event_id
      %w[engine base end].each { |key| code!(data[key], key) }
      whole!(data["clock"], -MAX_CLOCK..MAX_CLOCK, "clock")
    end

    def entry!(action, number)
      action!(action)
      fail!("n") unless action["n"] == number
      code!(action["fingerprint"], "fingerprint")
    end
  end
end
