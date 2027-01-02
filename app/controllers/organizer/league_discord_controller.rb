# frozen_string_literal: true

module Organizer
  # The league's Discord tab (organizer only, module discord, 2026-12-14): Add to Discord sends the organizer to
  # Discord, which comes back to #callback with a code; the server is the one Discord names for that code. The tab
  # (organizer/leagues/_discord, drawn by LeaguesController#show) then picks the channel, the player roles, the staff
  # role and the rest (#update); #destroy ends the link (the bot stays in the server until the server removes it).
  class LeagueDiscordController < OrganizerController
    require_owner only: %i[connect update destroy]
    public_actions :callback
    before_action(only: :connect) { only_look if admin_look? }

    SETTINGS = [:channel_id, :staff_role_id, :standings_post, :convoke, :invite_url,
                { player_role_ids: [] }].freeze

    def connect
      league = League.find(params.expect(:league_id))
      return redirect_to(tab(league), alert: t("league_discord.not_set_up")) unless Discord.configured?

      redirect_to authorize_url(league), allow_other_host: true
    end

    def callback # rubocop:disable Metrics/AbcSize -- the OAuth answer: state, code, guild and the redirect
      league = installing_league(Discord::InstallState.verify(params[:state]))
      return redirect_to(organizer_leagues_path, alert: t("league_discord.refused.state")) unless league
      return redirect_to(tab(league), alert: t("league_discord.refused.cancelled")) if params[:code].blank?

      connect_guild(league, Discord::Client.new.install_guild(params[:code], organizer_discord_callback_url))
    rescue Discord::Error
      redirect_to tab(league), alert: t("league_discord.refused.discord")
    end

    def update
      league = League.find(params.expect(:league_id))
      link = league.discord_link or return redirect_to(tab(league))
      refusal = refusal(link, settings)
      return redirect_to(tab(league), alert: t("league_discord.refused.#{refusal}")) if refusal

      Audit.record(:league_discord_changed, subject: link, event: league, channel_id: link.channel_id)
      redirect_to tab(league), notice: t("league_discord.saved")
    end

    def destroy
      league = League.find(params.expect(:league_id))
      link = league.discord_link
      if link
        link.update!(disconnected_at: Time.current)
        Audit.record(:league_discord_disconnected, subject: link, event: league, guild_id: link.guild_id)
      end
      redirect_to tab(league), notice: t("league_discord.disconnected")
    end

    private

    def tab(league) = organizer_league_path(league, tab: "discord")

    # The league a signed state names, when the state was made for this person and the league is still theirs.
    def installing_league(state)
      return unless state && state[:user_id] == current_user.id && current_organizer

      League.for_organizer(current_organizer).find_by(id: state[:league_id])
    end

    def authorize_url(league)
      query = { client_id: Discord.application_id, scope: "bot applications.commands",
                permissions: Discord::PERMISSIONS, response_type: "code",
                redirect_uri: organizer_discord_callback_url,
                state: Discord::InstallState.sign(league: league, user: current_user) }
      "https://discord.com/oauth2/authorize?#{query.to_query}"
    end

    # Reuses the league's row: a new server starts with nothing picked, the same server keeps its picks.
    def connect_guild(league, guild) # rubocop:disable Metrics/AbcSize, Metrics/MethodLength -- one link row from the guild Discord gave back
      guild_id = guild.is_a?(Hash) ? guild["id"].to_s : ""
      return redirect_to(tab(league), alert: t("league_discord.refused.discord")) unless guild_id.match?(LeagueDiscordLink::SNOWFLAKE)

      link = LeagueDiscordLink.find_or_initialize_by(league: league)
      if link.guild_id != guild_id
        link.assign_attributes(channel_id: nil, channel_name: nil, player_role_ids: [],
                               staff_role_id: nil)
      end
      link.update!(guild_id: guild_id, guild_name: guild["name"].to_s.first(100), connected_by: current_user,
                   connected_at: Time.current, disconnected_at: nil)
      Audit.record(:league_discord_connected, subject: link, event: league, guild_id: guild_id)
      redirect_to tab(league), notice: t("league_discord.connected", server: link.guild_name)
    end

    def settings
      params.expect(league_discord_link: SETTINGS)
    end

    # nil when saved; otherwise why not (a key of league_discord.refused).
    def refusal(link, given) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/MethodLength, Metrics/PerceivedComplexity -- one check per field of the form, in the order shown
      options = Discord::GuildOptions.new(link.guild_id)
      return :discord unless options.ok?

      roles = Array(given[:player_role_ids]).compact_blank.uniq
      return :player_roles_blank if roles.empty?

      channel = options.channel(given[:channel_id].to_s)
      staff = given[:staff_role_id].presence
      return :unknown_ids unless channel && roles.all? do |id|
        options.role?(id)
      end && (staff.nil? || options.role?(staff))

      link.assign_attributes(channel_id: channel.id, channel_name: channel.name.first(100), player_role_ids: roles,
                             staff_role_id: staff, standings_post: given[:standings_post],
                             convoke: given[:convoke] == "1", invite_url: given[:invite_url].to_s.strip.presence)
      return if link.save

      link.errors.added?(:channel_id, :taken) ? :channel_taken : :invalid
    rescue ActiveRecord::RecordNotUnique
      :channel_taken
    end
  end
end
