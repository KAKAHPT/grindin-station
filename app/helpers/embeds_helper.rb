# frozen_string_literal: true

# The box on an organizer's own site (EmbedsController).
module EmbedsHelper
  # "14 of 32 registered", or "14 registered" without a limit.
  def embed_count(event)
    max = event.maximum_participants
    return t("api_keys.box.registered", count: event.players_count) if max.infinite?

    t("api_keys.box.registered_of", count: event.players_count, max: max.to_i)
  end

  # Won, lost, drawn.
  def embed_record(participant)
    [participant.number_of_wins, participant.number_of_losses, participant.number_of_draws].join("-")
  end
end
