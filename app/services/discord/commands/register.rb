# frozen_string_literal: true

module Discord
  module Commands
    # /register [deck]: signs the person up for the channel's league exactly as the league page does
    # (Registrations::Enroll: open registration, one entry, the waiting list when full). The optional deck is a
    # Moxfield link kept as typed (the My decks import is the site's). Typing it is the player's yes to the league's
    # rules, as the sign-up box's tick is on the site; the answer links them.
    module Register
      ERRORS = { Registrations::Closed => "flash.alert.registration_closed",
                 Registrations::NotYetOpen => "flash.alert.registration_not_open_yet",
                 Registrations::Full => "flash.alert.registration_full",
                 Registrations::AlreadyEnrolled => "flash.alert.already_enrolled",
                 Registrations::JudgeOfEvent => "flash.alert.judge_of_event",
                 Registrations::NotInvited => "invitations.not_invited" }.freeze

      def self.call(context) # rubocop:disable Metrics/AbcSize -- the same checks as the league page's sign-up
        player = context.user.player or return Reply.private(I18n.t("flash.alert.no_player"))
        deck = EventParticipant.new(decklist: context.interaction.option(:deck))
        refusal = deck_refusal(deck)
        return Reply.private(refusal) if refusal

        participant = Registrations::Enroll.call(event: context.league, player: player, decklist: deck.decklist)
        Turbo::StreamsChannel.broadcast_refresh_later_to(context.league, :tables)
        answer(context, participant)
      rescue *ERRORS.keys => e
        Reply.private(I18n.t(ERRORS.fetch(e.class)))
      end

      def self.deck_refusal(deck)
        deck.validate
        deck.errors.where(:decklist).map(&:message).uniq.to_sentence.presence
      end

      def self.answer(context, participant) # rubocop:disable Metrics/AbcSize -- one answer per registration outcome
        league = context.league
        rules = I18n.t("discord.register.rules", url: "#{context.interaction.base_url}/leagues/#{league.to_param}")
        if participant.waitlisted?
          title = I18n.t("discord.register.waitlisted.title", position: participant.waitlist_position)
          return Reply.private("#{I18n.t('discord.register.waitlisted.text')}\n#{rules}", title: title)
        end

        deck = I18n.t(participant.decklist.present? ? "discord.register.deck_saved" : "discord.register.no_deck")
        text = [I18n.t("discord.register.done.text", count: league.playing_participants_count), deck, rules].join("\n")
        Reply.private(text, title: I18n.t("discord.register.done.title", league: league.name))
      end
      private_class_method :deck_refusal, :answer
    end
  end
end
