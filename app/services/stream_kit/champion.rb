# frozen_string_literal: true

module StreamKit
  # Who won: the winner of the closed final, or the first place of a tournament finished without one.
  module Champion
    def self.of(facts)
      final = facts[:rounds].rfind { |round| round[:final] }
      return final[:finished] ? final[:tables].first&.dig(:winner) : nil if final

      facts[:order].first if facts[:finished]
    end
  end
end
