# frozen_string_literal: true

module Discord
  module Commands
    module Staff
      # /cancel table:<game number> reason:<text>: voids a full table still to finish, as the organizer's Cancel table
      # (Leagues::Tables::DecideCancel.void): the game counts for nothing.
      module Cancel
        def self.call(context) # rubocop:disable Metrics/AbcSize -- the game, its reason, the answer
          number = context.interaction.option(:table).to_i
          table = Staff.game_pod(context, number)&.league_table
          return Reply.private(I18n.t("discord.staff.no_game", game: number)) unless table

          reason = context.interaction.option(:reason).to_s.first(300)
          Leagues::Tables::DecideCancel.void(table: table, by: context.user, reason: reason)
          text = I18n.t("discord.staff.cancelled", game: number)
          Staff.done(context, "cancel", text, subject: table, game: number, reason: reason)
        rescue Leagues::Tables::NotAllowed => e
          Reply.private(I18n.t("leagues.tables.not_allowed.#{e.message}"))
        end
      end
    end
  end
end
