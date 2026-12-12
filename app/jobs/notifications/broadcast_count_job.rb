# frozen_string_literal: true

module Notifications
  # Sends each person's bell its new unread count, live on whatever page they have open (owner, 2026-12-12: people
  # only notice the notice). Replaces the count alone (`notifications/_unread_count`), nothing else on the page.
  class BroadcastCountJob < ApplicationJob
    queue_as :default

    def perform(user_ids)
      User.where(id: user_ids).find_each do |user|
        Turbo::StreamsChannel.broadcast_replace_to(
          [user, :notifications],
          target: "notifications_unread_count", partial: "notifications/unread_count",
          locals: { unread: user.unread_notifications_count }
        )
      end
    end
  end
end
