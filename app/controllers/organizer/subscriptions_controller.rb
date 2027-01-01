# frozen_string_literal: true

module Organizer
  # Organizer mode → My Subscription (2026-12-10): where an organizer's plan will be chosen (a short
  # text for now; organizer tiers only, players never pay), the extras (the Stream Kit) and the organizer guide.
  class SubscriptionsController < OrganizerController
    require_organizer only: :show
    layout "application"

    def show; end
  end
end
