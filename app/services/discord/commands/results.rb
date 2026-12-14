# frozen_string_literal: true

module Discord
  module Commands
    # Results from Discord, the same steps as the league page (Leagues::Tables::Report, Results::Confirm,
    # Leagues::Tables::RequestCorrection). Buttons on the table message: "won" asks privately first (won_yes /
    # won_no answer by changing that private message), "draw" reports a draw, "confirm" confirms another
    # player's report. Slash commands /won, /draw act on the person's table in play; /correction on their last game.
    module Results
      PATTERN = /\At:(\h{8}-\h{4}-\h{4}-\h{4}-\h{12}):(won|won_yes|won_no|draw|confirm)\z/
      REFUSALS = { Leagues::Tables::NotAllowed => "leagues.tables.not_allowed",
                   ::Results::NotAllowed => "results.not_allowed" }.freeze

      def self.match?(custom_id) = PATTERN.match?(custom_id)

      # A button of a table's message.
      def self.call(context)
        id, action = PATTERN.match(context.interaction.custom_id).captures
        table = context.league.league_tables.find_by(id: id) or return Reply.private(I18n.t("discord.tables.gone"))

        act(context, table, action)
      end

      def self.won(context) = in_play(context) { |table| ask_won(table) }

      def self.draw(context) = in_play(context) { |table| act(context, table, "draw") }

      def self.correction(context)
        table = last_game(context) or return Reply.private(I18n.t("discord.results.no_game"))

        Leagues::Tables::RequestCorrection.call(table: table, participant: context.participant,
                                                reason: context.interaction.option(:reason))
        Turbo::StreamsChannel.broadcast_refresh_later_to(context.league, :tables)
        Reply.private(I18n.t("leagues.tables.notices.correction_requested"))
      rescue *REFUSALS.keys => e
        refused(e)
      end

      def self.act(context, table, action) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity -- one branch per button
        participant = context.participant or return Reply.private(I18n.t("discord.not_registered"))

        case action
        when "won" then ask_won(table)
        when "won_no" then Reply.update(I18n.t("discord.results.not_reported"))
        when "won_yes" then Reply.update(reported(table, participant, "win"))
        when "draw" then Reply.private(reported(table, participant, "draw"))
        else confirm(context, table, participant)
        end
      rescue *REFUSALS.keys => e
        action == "won_yes" ? Reply.update(refusal_text(e)) : refused(e)
      end

      def self.ask_won(table)
        reply = Reply.private(I18n.t("discord.results.confirm_won_text"), title: I18n.t("discord.results.confirm_won"))
        reply[:data][:components] = [{ type: 1, components: [
          { type: 2, style: 3, label: I18n.t("discord.results.answer_yes"), custom_id: "t:#{table.id}:won_yes" },
          { type: 2, style: 2, label: I18n.t("discord.results.answer_no"), custom_id: "t:#{table.id}:won_no" }
        ] }]
        reply
      end

      def self.reported(table, participant, result)
        closed = Leagues::Tables::Report.call(table: table, participant: participant, result: result)
        I18n.t("leagues.tables.notices.#{closed ? 'reported' : 'reported_pending'}")
      end

      def self.confirm(context, table, participant)
        pod = table.pod || raise(Leagues::Tables::NotAllowed, "not_in_play")
        ::Results::Confirm.call(pod: pod, participant: participant)
        Turbo::StreamsChannel.broadcast_refresh_later_to(context.league, :tables)
        Reply.private(I18n.t("leagues.tables.notices.confirmed"))
      end

      # The person's full table whose game has no result yet (also /link's).
      def self.in_play(context)
        participant = context.participant or return Reply.private(I18n.t("discord.not_registered"))
        table = context.league.league_tables.filled.joins(:seats, :pod)
          .where(league_table_seats: { event_participant_id: participant.id, active: true }).first
        table && !table.pod.finished? ? yield(table) : Reply.private(I18n.t("discord.results.no_table"))
      end

      def self.last_game(context)
        return unless context.participant

        context.league.league_tables.filled.joins(:seats)
          .where(league_table_seats: { event_participant_id: context.participant.id }).order(filled_at: :desc).first
      end

      def self.refusal_text(error)
        I18n.t("#{REFUSALS.fetch(error.class)}.#{error.message}")
      end

      def self.refused(error) = Reply.private(refusal_text(error))
      private_class_method :act, :ask_won, :reported, :confirm, :last_game, :refusal_text, :refused
    end
  end
end
