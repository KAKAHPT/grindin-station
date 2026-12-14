# frozen_string_literal: true

module Discord
  module Commands
    # /start3: the opener of a waiting table of exactly three starts it, when the league allows tables of three
    # (Leagues::Tables::StartWithThree).
    module Start3
      def self.call(context) # rubocop:disable Metrics/AbcSize -- the same checks as My round's Start with 3
        participant = context.participant or return Reply.private(I18n.t("discord.not_registered"))
        table = context.league.league_tables.waiting.find_by(opener: participant)
        return Reply.private(I18n.t("discord.tables.no_waiting")) unless table

        Leagues::Tables::StartWithThree.call(table: table, participant: participant)
        Turbo::StreamsChannel.broadcast_refresh_later_to(context.league, :tables)
        Reply.private(I18n.t("discord.tables.started"))
      rescue Leagues::Tables::NotAllowed => e
        Reply.private(I18n.t("leagues.tables.not_allowed.#{e.message}"))
      end
    end
  end
end
