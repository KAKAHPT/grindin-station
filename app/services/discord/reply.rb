# frozen_string_literal: true

module Discord
  # Discord's answers to one person (ephemeral: only they see them) as the Hashes the interactions endpoint renders.
  # A short card: a title, a line or two, and at most one link button. Never pings anyone (allowed_mentions empty).
  module Reply
    CHANNEL_MESSAGE = 4
    DEFERRED_MESSAGE = 5
    UPDATE_MESSAGE = 7
    EPHEMERAL = 64
    GOLD = 0xE9D58C
    LINK_BUTTON = 5

    def self.private(text = nil, title: nil, link: nil)
      embed = { title: title, description: text, color: GOLD }.compact
      data = { flags: EPHEMERAL, embeds: [embed], allowed_mentions: { parse: [] } }
      data[:components] = [{ type: 1, components: [{ type: 2, style: LINK_BUTTON, **link }] }] if link
      { type: CHANNEL_MESSAGE, data: data }
    end

    # "Thinking…" for the person only, while a job prepares the answer (Discord::Client#edit_interaction).
    def self.deferred = { type: DEFERRED_MESSAGE, data: { flags: EPHEMERAL } }

    # A message the whole channel sees. Only the users and roles given are pinged.
    def self.channel(content, users: [], roles: [], link: nil)
      data = { content: content, allowed_mentions: { parse: [], roles: roles, users: users } }
      data[:components] = [{ type: 1, components: [{ type: 2, style: LINK_BUTTON, **link }] }] if link
      { type: CHANNEL_MESSAGE, data: data }
    end

    # Changes the private message a button was pressed on (the Yes / No question), buttons gone.
    def self.update(text)
      { type: UPDATE_MESSAGE, data: { embeds: [{ description: text, color: GOLD }], components: [],
                                      allowed_mentions: { parse: [] } } }
    end

    # Why the person cannot use a command here (Discord::Context#refusal).
    def self.refused(reason, context) # rubocop:disable Metrics/AbcSize, Metrics/MethodLength -- one text per refusal, some with a link
      scope = "discord.refused.#{reason}"
      case reason
      when :wrong_channel
        channels = context.other_channels.map { |id| "<##{id}>" }.to_sentence
        private(I18n.t("#{scope}.text", channels: channels), title: I18n.t("#{scope}.title"))
      when :not_linked
        link = { label: I18n.t("#{scope}.button"), url: "#{context.interaction.base_url}/account?section=links" }
        private(I18n.t("#{scope}.text"), title: I18n.t("#{scope}.title"), link: link)
      when :no_role
        roles = context.link.player_role_ids.map { |id| "<@&#{id}>" }.join(" ")
        private("#{roles}\n#{I18n.t("#{scope}.text")}", title: I18n.t("#{scope}.title"))
      else
        private(I18n.t("#{scope}.text"), title: I18n.t("#{scope}.title"))
      end
    end
  end
end
