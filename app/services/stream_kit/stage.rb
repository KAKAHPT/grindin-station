# frozen_string_literal: true

module StreamKit
  # Kit#state read with its defaults: what is on stream now. Plain data with string keys, as it is stored.
  #
  # screen, layout; seq: grows when OBS must go to the screen; rev: grows with every command but a life change;
  # table: {round_id, number, seats: [participant ids as they sat when it went on stream]}; life_on, life: {id => n};
  # rotate: 0-3 (which seat is in the first corner); player_id (Player and Road so far); before: the screen to come
  # back to from Cameras only; casters: [{name, handle, source}]; names_until (ms): the casters' names over the table;
  # edits: {id => {name, country, commander}}; starting, break: {ends_at (ms)} or {left (ms)} when stopped;
  # by, at (ms): who pressed last.
  module Stage
    LIFE = 40
    CASTERS = [{ "name" => "", "handle" => "", "source" => "camera" }].freeze
    DEFAULTS = { "screen" => "starting", "layout" => "full", "seq" => 0, "rev" => 0, "table" => nil,
                 "life_on" => false, "life" => {}, "rotate" => 0, "player_id" => nil, "before" => nil,
                 "casters" => CASTERS, "names_until" => 0, "edits" => {}, "starting" => {}, "break" => {},
                 "by" => nil, "at" => 0 }.freeze

    def self.of(kit) = DEFAULTS.merge(kit.state.to_h).deep_dup
  end
end
