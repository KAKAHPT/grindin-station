# frozen_string_literal: true

# A league's Discord server and channel for the Grindin bot (module discord, 2026-12-14). One row per league: added
# with the bot (Organizer::LeagueDiscordController#callback), set on the league's Discord tab, and kept when
# disconnected (disconnected_at), so adding the bot again reuses it. Every id is a Discord snowflake as a string.
class LeagueDiscordLink < ApplicationRecord
  STANDINGS_POSTS = %w[after_game daily never].freeze
  LANGUAGES = %w[en pt es].freeze
  SNOWFLAKE = /\A\d{1,25}\z/
  # Shown on the public league page as "Join the server": Discord's own invite addresses only.
  INVITE = %r{\Ahttps://(discord\.gg|discord\.com/invite)/[A-Za-z0-9-]{2,64}\z}

  belongs_to :league
  belongs_to :connected_by, class_name: "User", optional: true

  scope :in_use, -> { where(disconnected_at: nil) }

  validates :guild_id, format: { with: SNOWFLAKE }
  validates :channel_id, :staff_role_id, format: { with: SNOWFLAKE }, allow_nil: true
  validates :standings_post, inclusion: { in: STANDINGS_POSTS }
  validates :language, inclusion: { in: LANGUAGES }
  validates :invite_url, format: { with: INVITE }, allow_blank: true
  validate :player_roles_given, if: :channel_id?
  validate :player_role_ids_are_ids
  validate :channel_free, if: -> { channel_id? && in_use? }

  def in_use? = disconnected_at.nil?

  # The channel is set and at least one player role: the bot can take commands there.
  def ready? = in_use? && channel_id.present? && player_role_ids.any?

  private

  def player_roles_given
    errors.add(:player_role_ids, :blank) if player_role_ids.empty?
  end

  def player_role_ids_are_ids
    errors.add(:player_role_ids, :invalid) unless player_role_ids.all? { |id| id.to_s.match?(SNOWFLAKE) }
  end

  def channel_free
    taken = self.class.in_use.where(guild_id: guild_id, channel_id: channel_id).where.not(id: id).exists?
    errors.add(:channel_id, :taken) if taken
  end
end
