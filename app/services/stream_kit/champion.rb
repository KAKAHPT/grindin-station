# frozen_string_literal: true

module StreamKit
  # Who won: the winner of the closed final, or the first place of a finished tournament without a top cut.
  module Champion
    def self.of(facts)
      final = facts[:rounds].rfind { |round| round[:final] }
      return final[:finished] ? final[:tables].first&.dig(:winner) : nil if final
      return unless facts[:over] && facts[:cut].empty?

      facts[:order].first
    end
  end
end
