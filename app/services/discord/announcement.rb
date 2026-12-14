# frozen_string_literal: true

module Discord
  # The bot's own posts in a league's channel, as Discord message JSON (Discord::AnnounceJob,
  # Discord::PostStandingsJob): the top 16, the league started, closed or cut (with the cut tables), a table about to
  # expire, a full table without a result for days. Names escaped; only the players or the staff role named are
  # pinged. Read in the link's language by the caller.
  class Announcement
    def initialize(league)
      @league = league
      @link = league.discord_link
    end

    def standings
      order = @league.standings_order
      return if order.empty?

      message(I18n.t("discord.standings.title", league: @league.name), Commands::Standings.block(order))
    end

    def started = message(I18n.t("discord.posts.started", league: @league.name), I18n.t("discord.posts.started_text"))

    def closed = message(I18n.t("discord.posts.closed", league: @league.name), I18n.t("discord.posts.closed_text"))

    # The cut's first round: one line per table with its four, each player mentioned once.
    def cut # rubocop:disable Metrics/AbcSize -- the cut round's tables and who to mention
      round = @league.rounds.where(type: "LeagueCutRound").order(:number).last or return
      pods = round.pods.includes(seatings: { event_participant: { player: :user } }).order(:number)
      seated = pods.flat_map { |pod| seated(pod) }
      ids = discord_ids(seated)
      message(I18n.t("discord.posts.cut", size: @league.top_cut_size), pods.map { cut_line(it, ids) }.join("\n"),
              users: seated.filter_map { ids[it.player&.user_id] })
    end

    def expiring(table_id)
      table = @league.league_tables.find_by(id: table_id)
      return unless table&.waiting?

      text = I18n.t("discord.posts.expiring_text", count: table.seats.count, size: League::TABLE_SIZE,
                                                   time: "<t:#{table.expires_at.to_i}:R>")
      message(I18n.t("discord.posts.expiring", name: Discord.escape(table.opener.name)), text)
    end

    def stale(table_id)
      table = @league.league_tables.find_by(id: table_id)
      return unless table&.pod

      role = @link.staff_role_id.presence
      text = I18n.t("discord.posts.stale_text", game: I18n.t("leagues.game", n: table.pod.round.number))
      message(I18n.t("discord.posts.stale"), text, roles: Array(role), content: role && "<@&#{role}>")
    end

    private

    def seated(pod) = pod.seatings.sort_by(&:order).map(&:event_participant)

    def cut_line(pod, ids)
      names = seated(pod).map { |participant| mention(participant, ids) }
      "• **#{I18n.t('discord.posts.cut_table', n: pod.number)}** · #{names.join(' · ')}"
    end

    def mention(participant, ids)
      id = ids[participant.player&.user_id]
      id ? "<@#{id}>" : Discord.escape(participant.name)
    end

    def discord_ids(participants)
      user_ids = participants.filter_map { it.player&.user_id }
      Identity.where(provider: "discord", user_id: user_ids).pluck(:user_id, :uid).to_h
    end

    def message(title, text, users: [], roles: [], content: nil)
      { content: content, embeds: [{ title: title, description: text, color: Reply::GOLD }],
        allowed_mentions: { parse: [], users: users, roles: roles } }.compact
    end
  end
end
