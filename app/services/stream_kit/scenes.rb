# frozen_string_literal: true

module StreamKit
  # The scenes of the kit, in OBS's list order: which screen each one shows and where its cameras go, in pixels of a
  # 1920 × 1080 picture. The one source for the scene file OBS imports (SceneFile) and for the holes the overlay leaves
  # (stream/live.js), so a camera always sits exactly in its hole.
  module Scenes
    WIDTH = 1920
    HEIGHT = 1080
    FULL = [0, 0, WIDTH, HEIGHT, 0].freeze
    CASTERS = { 1 => [[480, 136, 960, 540]], 2 => [[96, 136, 852, 479], [972, 136, 852, 479]],
                3 => [[96, 136, 560, 479], [680, 136, 560, 479], [1264, 136, 560, 479]] }
      .transform_values { |boxes| boxes.map { |box| [*box, 12] } }.freeze

    Scene = Data.define(:name, :screen, :layout, :cameras)

    # cameras: { source name => [x, y, width, height, corner] }
    ALL = [
      Scene.new("Starting", "starting", nil, {}),
      Scene.new("Table full", "table", "full", { "Table camera" => FULL }),
      Scene.new("Table side", "table", "side", { "Table camera" => [48, 136, 1344, 756, 12] }),
      Scene.new("Table side + cam", "table", "side_cam",
                { "Table camera" => [48, 136, 1344, 756, 12], "Player camera" => [1416, 136, 456, 256, 12] }),
      *CASTERS.map do |count, boxes|
        Scene.new("Casters #{count}", "casters", count.to_s,
                  boxes.each.with_index(1).to_h { |box, number| ["Caster #{number}", box] })
      end,
      Scene.new("Player", "player", nil, {}),
      Scene.new("Road so far", "road", nil, {}),
      Scene.new("Standings", "standings", nil, {}),
      Scene.new("Top cut", "cut", nil, {}),
      Scene.new("Champion", "champion", nil, { "Player camera" => [1000, 170, 824, 680, 12] }),
      Scene.new("Break", "break", nil, {}),
      Scene.new("End", "end", nil, {}),
      Scene.new("Cameras only", "cameras", nil, { "Table camera" => FULL })
    ].freeze

    SCREENS = ALL.map(&:screen).uniq.freeze
    LAYOUTS = %w[full side side_cam].freeze

    def self.named(name) = ALL.find { |scene| scene.name == name }

    # What the overlay needs to know: [{name, screen, layout, holes: [[x, y, w, h, corner], …]}]
    def self.for_page
      ALL.map { |s| { name: s.name, screen: s.screen, layout: s.layout, holes: s.cameras.values } }
    end
  end
end
