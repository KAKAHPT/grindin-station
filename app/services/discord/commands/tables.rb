# frozen_string_literal: true

module Discord
  module Commands
    # /tables: the league's tables waiting for players, each with its own Join button (only the person sees it).
    module Tables
      SHOWN = 25 # Discord's limit: five rows of five buttons

      def self.call(context) # rubocop:disable Metrics/AbcSize -- the list and one button per table
        tables = waiting(context.league)
        return Reply.private(I18n.t("discord.tables.none")) if tables.empty?

        reply = Reply.private(tables.map { |table| line(table) }.join("\n"), title: I18n.t("discord.tables.list_title"))
        reply[:data][:components] = tables.each_slice(5).map { |row| { type: 1, components: row.map { button(it) } } }
        reply
      end

      def self.waiting(league)
        league.league_tables.waiting.where(created_at: League::TABLE_WAIT.ago..)
          .includes(:seats, opener: :player).order(:created_at).limit(SHOWN).to_a
      end

      def self.line(table)
        I18n.t("discord.table.waiting.title", name: Discord.escape(table.opener.name), count: table.seats.size,
                                              size: League::TABLE_SIZE)
      end

      def self.button(table)
        label = "#{I18n.t('discord.table.buttons.join')} · #{table.opener.name}".truncate(80)
        { type: 2, style: 1, label: label, custom_id: "t:#{table.id}:join" }
      end
      private_class_method :waiting, :line, :button
    end
  end
end
