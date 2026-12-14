# frozen_string_literal: true

module Discord
  module Commands
    module Staff
      # /drop player:@someone: takes a player out of the league, as the organizer's Drop (Leagues::Leave).
      module Drop
        def self.call(context)
          participant = Staff.picked_participant(context)
          return Reply.private(I18n.t("discord.staff.not_in_league")) unless participant

          Leagues::Leave.call(league: context.league, participant: participant, by: context.user)
          text = I18n.t("league_desk.n_dropped", name: participant.name)
          Staff.done(context, "drop", text, subject: participant, participant_id: participant.id)
        rescue Leagues::Tables::NotAllowed => e
          Reply.private(I18n.t("leagues.tables.not_allowed.#{e.message}"))
        end
      end
    end
  end
end
