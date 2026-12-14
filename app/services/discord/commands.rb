# frozen_string_literal: true

module Discord
  # The bot's slash commands, registered for the whole application by `bin/rails discord:commands` (each deploy).
  # The names stay English everywhere (the site tells players to type /register); the descriptions come in the
  # three languages of the site (Discord has pt-BR only, and two Spanish).
  module Commands
    STRING = 3
    INTEGER = 4
    USER = 6
    GUILD = 0
    LOCALES = { "pt-BR" => :pt, "es-ES" => :es, "es-419" => :es }.freeze

    # name => its options ([name, type, required])
    OPTIONS = {
      register: [["deck", STRING, false]], leave: [], deck: [["link", STRING, true]], open: [], start3: [],
      won: [], draw: [], correction: [["reason", STRING, true]], judge: [], me: [], standings: [], tables: [],
      link: [["url", STRING, true]],
      cancel: [["table", INTEGER, true], ["reason", STRING, true]], fix: [["game", INTEGER, true]],
      drop: [["player", USER, true]], add: [["player", USER, true]], close: [], cut: []
    }.freeze
    NAMES = OPTIONS.keys.map(&:to_s).freeze

    def self.list = OPTIONS.map { |name, options| command(name, options) }

    def self.command(name, options)
      { name: name.to_s, type: 1, contexts: [GUILD], **described("discord.commands.#{name}.description"),
        options: options.map { |option, type, required| option(name, option, type, required) } }
    end

    def self.option(command, name, type, required)
      { name: name, type: type, required: required,
        **described("discord.commands.#{command}.options.#{name}") }
    end

    def self.described(key)
      { description: I18n.t(key, locale: :en),
        description_localizations: LOCALES.transform_values { |locale| I18n.t(key, locale: locale) } }
    end
  end
end
