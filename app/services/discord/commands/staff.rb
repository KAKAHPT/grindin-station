# frozen_string_literal: true

module Discord
  module Commands
    # The staff's commands (/cancel, /fix, /drop, /add, /close, /cut): the router lets them through only for someone
    # with the league's staff role in Discord who is also its staff on Grindin (Context#staff?). Each works through
    # the service the organizer's page uses and is audited with that person as the actor (discord_staff_command,
    # beside whatever the service records itself). Answers are private.
    module Staff
      def self.audit(context, command, subject: nil, **data)
        Audit.record(:discord_staff_command, actor: context.user, subject: subject || context.league,
                                             event: context.league, command: command, **data)
      end

      # The Grindin account behind a Discord user picked in a command's "player" option.
      def self.picked_user(context)
        uid = context.interaction.option(:player).to_s
        user = Identity.find_by(provider: "discord", uid: uid)&.user if uid.present?
        user unless user.nil? || user.blocked?
      end

      # The league game numbered `number` (its round), or nil.
      def self.game_pod(context, number)
        round = context.league.rounds.find_by(type: "LeagueGameRound", number: number.to_i)
        round&.pods&.first
      end

      def self.refresh(context) = Turbo::StreamsChannel.broadcast_refresh_later_to(context.league, :tables)

      # After a step went through: audited, the league page refreshed, `text` as the private answer.
      def self.done(context, command, text, subject: nil, **data)
        audit(context, command, subject: subject, **data)
        refresh(context)
        Reply.private(text)
      end

      # The picked player's entry in the league (not dropped), or nil.
      def self.picked_participant(context)
        player = picked_user(context)&.player or return
        context.league.event_participants.where(dropped: false).find_by(player: player)
      end
    end
  end
end
