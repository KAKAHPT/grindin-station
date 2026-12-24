# frozen_string_literal: true

module StreamKit
  # What goes with a report so an admin sees the situation without asking: the round, the table and screen on stream,
  # OBS and the dock's own last errors (short, as text). No names of players, no link, no key.
  module ReportContext
    ERRORS = 5
    ERROR_MAX = 200

    def self.for(kit, errors) # rubocop:disable Metrics/AbcSize
      state = Stage.of(kit)
      { round: Source.for(kit)[:rounds].last&.dig(:number), table: state.dig("table", "number"),
        screen: state["screen"],
        layout: state["layout"], obs: kit.obs["version"], obs_on: kit.obs_on?, control: kit.obs["level"],
        scene: kit.obs["scene"], practice: kit.practice?,
        errors: Array(errors).first(ERRORS).map { |line| line.to_s.first(ERROR_MAX) } }.compact
    end
  end
end
