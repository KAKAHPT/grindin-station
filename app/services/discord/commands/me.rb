# frozen_string_literal: true

module Discord
  module Commands
    # /me: the asker's place as a picture (Discord::Pictures::Player). Drawing takes longer than Discord's three
    # seconds, so the answer is "deferred" and Discord::MeCardJob fills it in; only the asker sees it.
    module Me
      def self.call(context)
        participant = context.participant
        return Reply.private(I18n.t("discord.not_registered")) unless participant&.enrolled?

        MeCardJob.perform_later(participant.id, context.interaction.token, I18n.locale.to_s)
        Reply.deferred
      end
    end
  end
end
