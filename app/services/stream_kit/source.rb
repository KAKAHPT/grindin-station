# frozen_string_literal: true

module StreamKit
  # Where a kit's facts come from: the event open in the dock, or the practice one.
  module Source
    def self.for(kit)
      return Practice.facts if kit.practice?

      kit.event ? Facts.for(kit.event) : Practice::NOTHING
    end
  end
end
