# frozen_string_literal: true

namespace :discord do
  desc "Register the Grindin bot's slash commands with Discord (run by each deploy; nothing without the bot's keys)"
  task commands: :environment do
    if Discord.configured?
      Discord::Client.new.put_commands(Discord::Commands.list)
      puts "Discord commands registered (#{Discord::Commands::NAMES.size})"
    else
      puts "Discord bot keys not set: no commands registered"
    end
  end
end
