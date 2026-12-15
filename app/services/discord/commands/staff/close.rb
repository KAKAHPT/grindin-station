# frozen_string_literal: true

module Discord
  module Commands
    module Staff
      # /close: no new tables; full ones play on (Leagues::Lifecycle.close), as the organizer's Close league.
      module Close
        def self.call(context) = Staff::Step.call(context, "close", :close, "closing")
      end
    end
  end
end
