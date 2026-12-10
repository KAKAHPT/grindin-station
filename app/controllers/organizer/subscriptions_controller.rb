# frozen_string_literal: true

module Organizer
  # Organizer mode → My Subscription (owner, 2026-12-10): where an organizer's plan will be chosen. A short text
  # for now; the plans come later (organizer tiers only, players never pay).
  class SubscriptionsController < OrganizerController
    require_organizer only: :show
    layout "application"

    def show; end
  end
end
