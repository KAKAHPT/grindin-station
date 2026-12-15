# frozen_string_literal: true

module Discord
  module Commands
    # /leave: the person leaves the channel's league as from the league page (Leagues::Leave: removed before the
    # start, a drop afterwards; refused at a full table still to finish).
    module Leave
      def self.call(context) # rubocop:disable Metrics/AbcSize -- the same checks as the league page's Leave
        participant = context.participant
        return Reply.private(I18n.t("discord.not_registered")) if participant.nil? || participant.dropped?

        Leagues::Leave.call(league: context.league, participant: participant, by: context.user)
        Turbo::StreamsChannel.broadcast_refresh_later_to(context.league, :tables)
        Reply.private(I18n.t("discord.leave.done", league: context.league.name))
      rescue Leagues::Tables::NotAllowed => e
        Reply.private(I18n.t("leagues.tables.not_allowed.#{e.message}"))
      end
    end
  end
end
