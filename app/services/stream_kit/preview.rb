# frozen_string_literal: true

module StreamKit
  # The practice event on a screen, in an organizer's look: the pictures on the settings page.
  module Preview
    SCREENS = { "table" => { "screen" => "table", "layout" => "full" },
                "side" => { "screen" => "table", "layout" => "side" },
                "starting" => { "screen" => "starting" }, "player" => { "screen" => "player" } }.freeze

    def self.state(kit, event, screen)
      seats = Practice::ROUNDS.last[1].first.map { |index| Practice.id(index) }
      state = Stage::DEFAULTS.merge("table" => { "round_id" => "practice-round-4", "number" => 2, "seats" => seats },
                                    "player_id" => seats.first,
                                    "starting" => { "left" => 15 * 60_000 }).merge(SCREENS.fetch(screen))
      facts = screen == "starting" ? Practice.facts.merge(rounds: []) : Practice.facts
      LiveState.new(kit, state: state, facts: facts, look: kit.brand_for(event)).to_h
    end
  end
end
