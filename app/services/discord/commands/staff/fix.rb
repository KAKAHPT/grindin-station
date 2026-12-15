# frozen_string_literal: true

module Discord
  module Commands
    module Staff
      # /fix game:<number>: the game's four players and Draw as buttons (custom_id "f:<pod id>:<participant id|draw|
      # keep>"), Keep too while a player asked for a correction. A pick sets the result as the organizer's Enter result
      # does (Results::Apply), or answers the correction (Leagues::Tables::ResolveCorrection). Only while league games
      # may still change (play, closing, closed), as on the site.
      module Fix
        UUID = /\h{8}-\h{4}-\h{4}-\h{4}-\h{12}/
        PATTERN = /\Af:(#{UUID}):(#{UUID}|draw|keep)\z/
        OPEN_STATES = %w[play closing closed].freeze

        def self.match?(custom_id) = PATTERN.match?(custom_id)

        def self.call(context) # rubocop:disable Metrics/AbcSize -- the button or the question
          return pick(context) if context.interaction.type == Interaction::COMPONENT

          number = context.interaction.option(:game).to_i
          pod = Staff.game_pod(context, number)
          return Reply.private(I18n.t("discord.staff.no_game", game: number)) unless pod&.league_table

          reply = Reply.private(I18n.t("discord.staff.fix_question"), title: I18n.t("leagues.game", n: number))
          reply[:data][:components] = rows(pod).map { |buttons| { type: 1, components: buttons } }
          reply
        end

        # The four players (the current winner highlighted), then Draw and, with a correction asked, Keep.
        def self.rows(pod) # rubocop:disable Metrics/AbcSize -- two rows of buttons
          seated = pod.seatings.includes(event_participant: { player: :user }).sort_by(&:order)
          winner = pod.current_results.find { it.is_a?(Win) }&.event_participant_id
          players =
            seated.map(&:event_participant).map do |player|
              button(pod, player.id, player.name.truncate(80), current: winner == player.id)
            end
          others = [button(pod, "draw", I18n.t("discord.staff.fix_draw"))]
          others << button(pod, "keep", I18n.t("discord.staff.fix_keep")) if pod.league_table.correction_pending?
          [players, others]
        end

        def self.button(pod, value, label, current: false)
          { type: 2, style: current ? 1 : 2, label: label, custom_id: "f:#{pod.id}:#{value}" }
        end

        def self.pick(context) # rubocop:disable Metrics/AbcSize -- the pick, its audit and the answer
          pod_id, result = PATTERN.match(context.interaction.custom_id).captures
          table = open_table(context, pod_id)
          return Reply.update(I18n.t("league_desk.e_transition")) unless table

          apply(context, table, result)
          Staff.audit(context, "fix", subject: table.pod, game: table.pod.round.number, result: result)
          Staff.refresh(context)
          Reply.update(I18n.t("league_desk.n_result"))
        rescue Leagues::Tables::NotAllowed, ::Results::NotAllowed => e
          scope = e.is_a?(::Results::NotAllowed) ? "results.not_allowed" : "leagues.tables.not_allowed"
          Reply.update(I18n.t("#{scope}.#{e.message}"))
        end

        def self.open_table(context, pod_id)
          return unless context.league.state.in?(OPEN_STATES)

          rounds = { event_id: context.league.id, type: "LeagueGameRound" }
          Pod.joins(:round).where(rounds: rounds).find_by(id: pod_id)&.league_table
        end

        def self.apply(context, table, result)
          if table.correction_pending?
            return Leagues::Tables::ResolveCorrection.call(table: table, by: context.user, result: result)
          end

          pod = table.pod
          winner = pod.event_participants.find_by(id: result) unless result.in?(%w[draw keep])
          raise Leagues::Tables::NotAllowed, "invalid_result" if winner.nil? && result != "draw"

          ::Results::Apply.call(pod: pod, type: winner ? "Win" : "Draw", winner: winner, by: context.user)
          pod.clear_report_state!
        end
        private_class_method :rows, :button, :pick, :open_table, :apply
      end
    end
  end
end
