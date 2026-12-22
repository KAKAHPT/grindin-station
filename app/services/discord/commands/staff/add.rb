# frozen_string_literal: true

module Discord
  module Commands
    module Staff
      # /add player:@someone: signs a player with a Grindin account linked to Discord up for the league
      # (Registrations::Enroll, the waiting list when full), as the organizer's Add player does: the staff member
      # answers for the league's rules, as the Add player box's tick does on the site.
      module Add
        def self.call(context)
          player = Staff.picked_user(context)&.player
          return Reply.private(I18n.t("discord.staff.not_linked")) unless player

          participant = Registrations::Enroll.call(event: context.league, player: player, by_organizer: true)
          Staff.done(context, "add", added(participant), subject: participant, participant_id: participant.id)
        rescue *Register::ERRORS.keys => e
          Reply.private(I18n.t(Register::ERRORS.fetch(e.class)))
        end

        def self.added(participant)
          key = participant.waitlisted? ? "discord.staff.added_waitlist" : "discord.staff.added"
          I18n.t(key, name: participant.name, position: participant.waitlist_position)
        end
        private_class_method :added
      end
    end
  end
end
