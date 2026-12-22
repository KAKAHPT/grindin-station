# frozen_string_literal: true

module Discord
  # Who is who for one interaction: the league is the one set up for this server and channel, the person is the
  # Grindin account that linked this Discord user (identities, provider discord), and the roles come from the signed
  # payload only. `refusal(kind)` (:player, or a staff command's desk action :run | :roster | :score) is nil when the
  # command may run, else why not: :no_league | :wrong_channel | :not_linked | :no_role | :not_staff.
  class Context
    STAFF_KINDS = LeaguesHelper::LEAGUE_DESK_ROLES.keys.freeze

    attr_reader :interaction, :link

    def self.for(interaction) = new(interaction)

    def initialize(interaction)
      @interaction = interaction
      @link = find_link
    end

    def league = link&.league

    def user
      return @user if defined?(@user)

      found = Identity.find_by(provider: "discord", uid: interaction.user_id)&.user if interaction.user_id.present?
      @user = found unless found.nil? || found.blocked?
    end

    # The person's entry in the league (any state: waiting list and dropped included), or nil.
    def participant
      return @participant if defined?(@participant)

      @participant = user&.player && league&.event_participants&.find_by(player: user.player)
    end

    def player? = link.present? && link.player_role_ids.intersect?(interaction.role_ids)

    # The staff role in Discord and, on Grindin, a role on the league's staff that may do `what` on the organizer's
    # page (LeaguesHelper::LEAGUE_DESK_ROLES: :run, :roster, :score), so Discord never gives more than the site.
    def staff?(what = :score)
      return false unless link&.staff_role_id.present? && interaction.role_ids.include?(link.staff_role_id)

      user.present? && user.staff_role_for(league).in?(LeaguesHelper::LEAGUE_DESK_ROLES.fetch(what))
    end

    def refusal(kind) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity -- one refusal per missing step, in order
      known!(kind)
      return :no_league if league&.canceled? # hidden everywhere; the bot answers again if it comes back
      return (other_channels.any? ? :wrong_channel : :no_league) unless link&.ready?
      return :not_linked if user.nil?
      return :no_role if kind == :player && !player?

      :not_staff if STAFF_KINDS.include?(kind) && !staff?(kind)
    end

    # The channels of this server that hold a Grindin league in use.
    def other_channels
      return [] if interaction.guild_id.blank?

      LeagueDiscordLink.in_use.joins(:league).where(guild_id: interaction.guild_id).where.not(channel_id: nil)
        .where.not(events: { state: League.states.fetch("canceled") }).pluck(:channel_id)
    end

    private

    def known!(kind)
      raise ArgumentError, "unknown kind #{kind.inspect}" unless kind == :player || STAFF_KINDS.include?(kind)
    end

    def find_link
      return if interaction.guild_id.blank? || interaction.channel_id.blank?

      LeagueDiscordLink.in_use.includes(:league).find_by(guild_id: interaction.guild_id,
                                                         channel_id: interaction.channel_id)
    end
  end
end
