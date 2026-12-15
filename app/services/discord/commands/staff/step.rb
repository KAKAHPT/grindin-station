# frozen_string_literal: true

module Discord
  module Commands
    module Staff
      # One of the league's steps (Leagues::Lifecycle) from Discord, with the organizer page's notices (Make cut with
      # nobody qualified finishes the league).
      module Step
        def self.call(context, command, step, done)
          league = context.league
          Leagues::Lifecycle.public_send(step, league, by: context.user)
          Staff.done(context, command, I18n.t("league_desk.n_#{league.finished? ? 'finished' : done}"),
                     state: league.state)
        rescue Leagues::Lifecycle::NotAllowed => e
          Reply.private(I18n.t("league_desk.e_#{e.message}", default: I18n.t("league_desk.e_transition")))
        end
      end
    end
  end
end
