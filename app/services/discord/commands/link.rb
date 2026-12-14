# frozen_string_literal: true

module Discord
  module Commands
    # /link <url>: a player at a table in play pastes the online game's link (SpellTable, Convoke…). It replaces
    # any link before it and shows on the table's message and, for the table's players, on the league page.
    module Link
      def self.call(context)
        url = context.interaction.option(:url).to_s.strip
        return Reply.private(I18n.t("discord.link.invalid")) unless Convoke.link?(url)

        Results.in_play(context) do |table|
          table.update!(game_url: url, game_password: nil, game_link_source: "pasted")
          Turbo::StreamsChannel.broadcast_refresh_later_to(context.league, :tables)
          Reply.private(I18n.t("discord.link.saved"))
        end
      end
    end
  end
end
