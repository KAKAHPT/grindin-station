# frozen_string_literal: true

module Discord
  module Commands
    # /judge: a judge called to the asker's table in play, as the league page's Call a judge (JudgeCalls::Open, one
    # open call per table). The channel is told (owner's pick A): the staff role and the four players are mentioned,
    # with Open Judge Center for the staff. A second call while one is open answers privately.
    module Judge
      def self.call(context)
        return Reply.private(I18n.t("discord.judge.judges_off")) unless context.league.judge_center_enabled

        Results.in_play(context) do |table|
          pod = table.pod
          next Reply.private(I18n.t("discord.judge.already")) if pod.open_judge_call?

          JudgeCalls::Open.call(event: context.league, pod: pod, participant: context.participant,
                                reason: I18n.t("play.judge_requested"))
          announce(context, table)
        end
      end

      def self.announce(context, table)
        seated = seated(table)
        ids = discord_ids(seated)
        role = context.link.staff_role_id.presence
        Reply.channel([role && "<@&#{role}>", text(table, seated, ids)].compact.join(" "),
                      roles: Array(role), users: seated.filter_map { ids[user_id(it)] }, link: center(context))
      end

      def self.text(table, seated, ids)
        players = seated.map { |participant| person(participant, ids) }.join(" ")
        I18n.t("discord.judge.called", name: Discord.escape(table.opener.name), players: players)
      end

      def self.seated(table)
        table.pod.seatings.includes(event_participant: { player: :user }).sort_by(&:order).map(&:event_participant)
      end

      def self.user_id(participant) = participant.player&.user_id

      def self.discord_ids(seated)
        Identity.where(provider: "discord", user_id: seated.filter_map { user_id(it) }).pluck(:user_id, :uid).to_h
      end

      def self.person(participant, ids)
        id = ids[user_id(participant)]
        id ? "<@#{id}>" : "**#{Discord.escape(participant.name)}**"
      end

      def self.center(context)
        path = Rails.application.routes.url_helpers.organizer_league_path(context.league, tab: "judge")
        { label: I18n.t("discord.judge.open_center"), url: "#{context.interaction.base_url}#{path}" }
      end
      private_class_method :announce, :text, :seated, :user_id, :discord_ids, :person, :center
    end
  end
end
