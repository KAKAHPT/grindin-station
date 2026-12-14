# frozen_string_literal: true

module Discord
  # Turns a signed interaction into Discord's answer (a Hash rendered as JSON). The commands and buttons come in
  # the next steps; until then any other interaction gets a private "not available" line.
  module Router
    CHANNEL_MESSAGE = 4
    EPHEMERAL = 64

    def self.call(_payload)
      { type: CHANNEL_MESSAGE, data: { content: I18n.t("discord.reply.unknown"), flags: EPHEMERAL } }
    end
  end
end
