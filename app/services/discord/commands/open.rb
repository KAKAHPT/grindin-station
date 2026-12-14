# frozen_string_literal: true

module Discord
  module Commands
    # /lfg (looking for game): the person opens a table of the channel's league, as from the league page
    # (Leagues::Tables::Open); its message then appears in the channel (Discord::SyncTableJob).
    module Open
      def self.call(context)
        participant = context.participant or return Reply.private(I18n.t("discord.not_registered"))

        Leagues::Tables::Open.call(league: context.league, participant: participant)
        Turbo::StreamsChannel.broadcast_refresh_later_to(context.league, :tables)
        Reply.private(I18n.t("discord.tables.opened"))
      rescue Leagues::Tables::NotAllowed => e
        Reply.private(I18n.t("leagues.tables.not_allowed.#{e.message}"))
      end
    end
  end
end
