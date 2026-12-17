# frozen_string_literal: true

# Pairing tests: whether two players of an event have already sat at the same table (the app reads opponents itself).
module PairingMeetings
  def met?(player, other) = player.opponents.include?(other)
end
