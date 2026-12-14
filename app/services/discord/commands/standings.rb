# frozen_string_literal: true

module Discord
  module Commands
    # /standings: the league's top 16 in the site's own order (League#standings_order), and the asker's place under
    # a rule when they are further down, as one coloured code block (owner's pick B): places 1 to 3 gold, scores
    # cyan, records grey, the asker's line green. Discord on phones shows it without colours. Only the asker sees it.
    module Standings
      TOP = 16
      NAME = 16
      RESET = "\e[0m"
      GOLD = "\e[1;33m"
      PLAIN = "\e[0;37m"
      CYAN = "\e[0;36m"
      GREY = "\e[0;30m"
      MINE = "\e[1;32m"

      def self.call(context)
        order = context.league.standings_order
        return Reply.private(I18n.t("discord.standings.none")) if order.empty?

        mine = order.index { |row| row.id == context.participant&.id }
        Reply.private(block(order, mine), title: I18n.t("discord.standings.title", league: context.league.name))
      end

      # The coloured code block: the top 16, and the line of `mine` (an index in `order`) under a rule when lower.
      def self.block(order, mine = nil)
        lines = order.first(TOP).each_with_index.map { |row, index| line(row, index + 1, mine: index == mine) }
        lines += ["#{GREY}#{'─' * 34}#{RESET}", line(order[mine], mine + 1, mine: true)] if mine && mine >= TOP
        "```ansi\n#{lines.join("\n")}\n```"
      end

      def self.line(row, place, mine:) # rubocop:disable Metrics/AbcSize -- one row: place, name, score, record
        name = row.name.to_s.delete("`").squish.truncate(NAME, omission: "…").ljust(NAME)
        score = ActiveSupport::NumberHelper.number_to_delimited(row.league_score.to_i).rjust(6)
        record = [row.number_of_wins, row.number_of_losses, row.number_of_draws].join("-")
        return "#{MINE}#{place.to_s.rjust(2)} #{name} #{score} #{record}#{RESET}" if mine

        "#{place <= 3 ? GOLD : PLAIN}#{place.to_s.rjust(2)} #{name}#{CYAN} #{score} #{GREY}#{record}#{RESET}"
      end
      private_class_method :line
    end
  end
end
