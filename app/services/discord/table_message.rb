# frozen_string_literal: true

module Discord
  # The one message a league table has in its channel (owner's look, 2026-12-14), as Discord's message JSON:
  # waiting "Table of Rui · 2/4" with Join · Leave; the pod closed with the four in seat order, mentioned once, and
  # I won · Draw (plus the game's link when there is one); the game finished "Rui won · +300 points" with every
  # player's change; closed, expired or cancelled with no buttons. Names are escaped and nothing pings but the pod's
  # four players; no e-mail is ever read.
  class TableMessage # rubocop:disable Metrics/ClassLength -- the table message in each of its states
    RESULT_FILE = "result.png"
    WAITING_COLOR = 0x7C8591
    PLAYING_COLOR = 0xE9D58C
    FINISHED_COLOR = 0x4ADE80
    OVER_COLOR = 0x5B616A

    def self.for(table, locale:) = I18n.with_locale(locale) { new(table).payload }

    def initialize(table)
      @table = table
      @league = table.league
    end

    def payload
      if @table.waiting? then waiting
      elsif @table.filled? && @table.pod&.finished? then finished
      elsif @table.filled? then playing
      else over
      end
    end

    private

    def waiting # rubocop:disable Metrics/AbcSize -- seats, free seats and the closing time
      seated = @table.participants.includes(:player).to_a
      title = I18n.t("discord.table.waiting.title", name: Discord.escape(@table.opener.name),
                                                    count: seated.size, size: League::TABLE_SIZE)
      lines = seated.map { |participant| "• #{person(participant)}" }
      lines << I18n.t("discord.table.waiting.closes", time: "<t:#{@table.expires_at.to_i}:R>")
      message(title, lines, WAITING_COLOR,
              buttons: [button("join", 1), button("leave", 2)])
    end

    def playing # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity -- seats, report waiting, buttons and the online game
      seatings = pod_seatings
      lines = seatings.map { |seating| seat_line(seating, person(seating.event_participant)) }
      lines << I18n.t("discord.table.playing.cancel_pending") if @table.cancel_pending?
      lines << pending_line if @table.pod.pending_result
      buttons = @table.pod.pending_result ? [button("confirm", 3)] : [button("won", 3), button("draw", 2)]
      buttons << link_button if @table.game_url.present?
      lines << game_line
      ids = seatings.filter_map { |seating| discord_ids[seating.event_participant.player&.user_id] }
      title = I18n.t("discord.table.playing.title", game: game_number)
      message(title, lines, PLAYING_COLOR, buttons: buttons, content: ids.map { "<@#{it}>" }.join(" "), users: ids)
    end

    def finished # rubocop:disable Metrics/AbcSize, Metrics/MethodLength -- the result line and each seat's points
      changes = Scoring::PointWager.new(@league).changes_for(@table.pod) || {}
      winner = @table.pod.current_results.find { |result| result.is_a?(Win) }&.event_participant
      head =
        if winner
          I18n.t("discord.table.won", name: Discord.escape(winner.name), points: signed(changes[winner.id]))
        else
          I18n.t("discord.table.draw")
        end
      lines =
        pod_seatings.map do |seating|
          seat_line(seating,
                    "#{person(seating.event_participant)} · #{signed(changes[seating.event_participant_id])}")
        end
      with_picture(message(I18n.t("discord.table.finished.title", game: game_number), [head, "", *lines],
                           FINISHED_COLOR))
    end

    # The result picture (Discord::Pictures::Result) under the text, sent as the message's one file; the text keeps
    # the four mentions, which a picture cannot hold. Without libvips or when drawing fails, the text goes alone.
    def with_picture(message)
      png = Pictures::Result.png(@table.pod)
      message[:embeds][0][:image] = { url: "attachment://#{RESULT_FILE}" }
      message.merge(attachments: [{ id: 0, filename: RESULT_FILE }], files: [{ name: RESULT_FILE, data: png }])
    rescue LoadError, Vips::Error => e
      Rails.logger.warn("Discord result picture not drawn (#{e.class.name})")
      message
    end

    def over
      key = { "closed" => "closed", "expired" => "expired" }.fetch(@table.state, "cancelled")
      title = I18n.t("discord.table.#{key}.title", name: Discord.escape(@table.opener.name), game: game_number)
      message(title, [I18n.t("discord.table.#{key}.text")], OVER_COLOR)
    end

    # The online game: its password when Convoke gave one, or the way to paste a link when there is none coming.
    def game_line
      if @table.game_url.present?
        return if @table.game_password.blank?

        return "\n#{I18n.t('discord.table.password', password: Discord.escape(@table.game_password))}"
      end
      return if @table.game_link_source != "failed" && Convoke::CreateGameJob.wanted?(@table)

      "\n#{I18n.t('discord.table.no_link')}"
    end

    # A report waiting for another player: who reported what.
    def pending_line
      result = @table.pod.pending_result
      winner = result["type"] == "Win" && @table.pod.event_participants.find_by(id: result["winner_id"])
      reported =
        if winner
          I18n.t("discord.table.pending_win",
                 name: Discord.escape(winner.name))
        else
          I18n.t("discord.table.pending_draw")
        end
      "\n#{reported}"
    end

    def message(title, lines, color, buttons: [], content: nil, users: []) # rubocop:disable Metrics/ParameterLists -- the parts of one Discord message
      components = buttons.any? ? [{ type: 1, components: buttons }] : []
      { content: content.to_s, embeds: [{ title: title, description: lines.compact.join("\n"), color: color }],
        components: components, allowed_mentions: users.any? ? { parse: [], users: users } : { parse: [] } }
    end

    def button(action, style)
      { type: 2, style: style, label: I18n.t("discord.table.buttons.#{action}"), custom_id: "t:#{@table.id}:#{action}" }
    end

    def link_button
      { type: 2, style: 5, label: I18n.t("discord.table.buttons.play_online"), url: @table.game_url }
    end

    def seat_line(seating, text) = I18n.t("discord.table.seat", number: seating.order, player: text)

    def pod_seatings = @table.pod.seatings.includes(event_participant: :player).to_a

    # A linked player is mentioned (<@id>); anyone else is their escaped name in bold.
    def person(participant)
      id = discord_ids[participant.player&.user_id]
      id ? "<@#{id}>" : "**#{Discord.escape(participant.name)}**"
    end

    def discord_ids
      @discord_ids ||=
        begin
          ids = @table.seats.pluck(:event_participant_id) + Array(@table.pod&.seatings&.pluck(:event_participant_id))
          user_ids = Player.joins(:event_participations).where(event_participants: { id: ids }).distinct.pluck(:user_id)
          Identity.where(provider: "discord", user_id: user_ids).pluck(:user_id, :uid).to_h
        end
    end

    def game_number = @table.pod&.round&.number

    def signed(points) = points.to_i.positive? ? "+#{points}" : points.to_i.to_s
  end
end
