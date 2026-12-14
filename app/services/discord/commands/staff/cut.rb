# frozen_string_literal: true

module Discord
  module Commands
    module Staff
      # /cut: makes the top cut (Leagues::Lifecycle.make_cut), or finishes the league by the standings when nobody
      # qualifies, as the organizer's Make cut.
      module Cut
        def self.call(context) = Staff::Step.call(context, "cut", :make_cut, "finals")
      end
    end
  end
end
