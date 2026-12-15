# frozen_string_literal: true

module Discord
  module Commands
    # Join and Leave on a table's message (custom_id "t:<table id>:join|leave"): the same steps as the league page.
    # The table must belong to the league of the channel the button was pressed in.
    module TableButton
      PATTERN = /\At:(\h{8}-\h{4}-\h{4}-\h{4}-\h{12}):(join|leave)\z/

      def self.match?(custom_id) = PATTERN.match?(custom_id)

      def self.call(context) # rubocop:disable Metrics/AbcSize -- Join and Leave with their refusals
        id, action = PATTERN.match(context.interaction.custom_id).captures
        table = context.league.league_tables.find_by(id: id) or return Reply.private(I18n.t("discord.tables.gone"))
        participant = context.participant or return Reply.private(I18n.t("discord.not_registered"))

        action == "join" ? join(table, participant) : leave(table, participant)
        Turbo::StreamsChannel.broadcast_refresh_later_to(context.league, :tables)
        Reply.private(I18n.t(action == "join" ? "discord.tables.joined" : "discord.tables.left"))
      rescue Leagues::Tables::NotAllowed => e
        Reply.private(I18n.t("leagues.tables.not_allowed.#{e.message}"))
      end

      def self.join(table, participant) = Leagues::Tables::Join.call(table: table, participant: participant)
      def self.leave(table, participant) = Leagues::Tables::Leave.call(table: table, participant: participant)
      private_class_method :join, :leave
    end
  end
end
