# frozen_string_literal: true

module Discord
  # Turns a signed interaction into Discord's answer (a Hash rendered as JSON), in the person's Discord language.
  # A command first passes Discord::Context's checks for its kind (player, or the desk action a staff command needs:
  # :run, :roster, :score, as on the organizer's page), then runs.
  module Router
    COMMANDS = {
      "register" => [:player, Commands::Register],
      "leave" => [:player, Commands::Leave],
      "deck" => [:player, Commands::Deck],
      "lfg" => [:player, Commands::Open],
      "start3" => [:player, Commands::Start3],
      "tables" => [:player, Commands::Tables],
      "won" => [:player, Commands::Results.method(:won)],
      "draw" => [:player, Commands::Results.method(:draw)],
      "correction" => [:player, Commands::Results.method(:correction)],
      "link" => [:player, Commands::Link],
      "judge" => [:player, Commands::Judge],
      "me" => [:player, Commands::Me],
      "standings" => [:player, Commands::Standings],
      "cancel" => [:score, Commands::Staff::Cancel],
      "fix" => [:score, Commands::Staff::Fix],
      "drop" => [:roster, Commands::Staff::Drop],
      "add" => [:roster, Commands::Staff::Add],
      "close" => [:run, Commands::Staff::Close],
      "cut" => [:run, Commands::Staff::Cut]
    }.freeze
    BUTTONS = [[:player, Commands::TableButton], [:player, Commands::Results], [:score, Commands::Staff::Fix]].freeze

    def self.call(payload, base_url:)
      interaction = Interaction.new(payload, base_url: base_url)
      I18n.with_locale(interaction.locale) { answer(interaction) }
    end

    def self.answer(interaction)
      kind, command = find(interaction)
      return Reply.private(I18n.t("discord.reply.unknown")) unless command

      context = Context.for(interaction)
      refusal = context.refusal(kind)
      return Reply.refused(refusal, context) if refusal

      command.call(context)
    end

    def self.find(interaction)
      case interaction.type
      when Interaction::COMMAND then COMMANDS[interaction.command]
      when Interaction::COMPONENT then BUTTONS.find { |_, handler| handler.match?(interaction.custom_id) }
      end
    end
    private_class_method :answer, :find
  end
end
