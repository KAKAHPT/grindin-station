# frozen_string_literal: true

module Organizers
  class Community
    # User#profile_visible_to? for a whole list: one question, whoever is in it.
    class Visibility
      def initialize(viewer)
        @viewer = viewer
      end

      def open?(user) = !user.anonymized? && shown?(user.id, user.visibility)

      # Of an account that is not removed.
      def shown?(user_id, visibility)
        return true if visibility == "public" || user_id == @viewer&.id

        visibility == "participants" && mates.include?(user_id)
      end

      private

      # Whoever is or was in an event with the viewer.
      def mates
        @mates ||=
          begin
            with_account = EventParticipant.joins(:player).where.not(players: { user_id: nil })
            mine = with_account.where(players: { user_id: @viewer&.id }).select(:event_id)
            with_account.where(event_id: mine).distinct.pluck("players.user_id").to_set
          end
      end
    end
  end
end
