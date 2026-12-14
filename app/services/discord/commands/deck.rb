# frozen_string_literal: true

module Discord
  module Commands
    # /deck <link>: the person's decklist for the channel's league (a Moxfield link), changed as from the league
    # page's box until the league ends.
    module Deck
      def self.call(context) # rubocop:disable Metrics/AbcSize -- the same checks as the league page's decklist save
        participant = context.participant
        return Reply.private(I18n.t("discord.not_registered")) if participant.nil? || participant.dropped?
        return Reply.private(I18n.t("leagues.registration.deck_closed")) if context.league.finished?

        participant.decklist = context.interaction.option(:link)
        return Reply.private(I18n.t("discord.deck.saved")) if participant.save

        Reply.private(participant.errors.map(&:message).uniq.to_sentence)
      end
    end
  end
end
