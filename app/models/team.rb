# frozen_string_literal: true

# A team of players (the rankings' Teams tab counts its five best contributions). Created by a player, its captain (the
# owner): accepts join requests, invites and removes players, up to MAX_MEMBERS accepted members. Its public page is
# /teams/:slug, which the captain edits (Teams::Page reads what it shows).
class Team < ApplicationRecord
  include PublicPage

  MAX_MEMBERS = 5
  # The teams listed at a time to whoever has none; more are found by name.
  LISTED = 20
  LOCATION_MAX = 80
  DESCRIPTION_MAX = 300
  LINK_MAX = 300

  belongs_to :owner, class_name: "User", optional: true
  has_many :memberships, class_name: "TeamMembership", dependent: :destroy
  has_many :members, -> { merge(TeamMembership.accepted) }, through: :memberships, source: :user

  normalizes :name, with: ->(name) { name.strip.squeeze(" ") }
  normalizes :location, :description, with: ->(text) { text.squish.presence }
  validates :name, presence: true, length: { maximum: 30 }, uniqueness: { case_sensitive: false }
  validates :location, length: { maximum: LOCATION_MAX }
  validates :description, length: { maximum: DESCRIPTION_MAX }
  validate :links_fit

  before_validation :assign_slug, on: :create, if: -> { slug.blank? }
  after_update :rename_in_rankings, if: :saved_change_to_name?
  # A rebuild at work has read the old name already: another one puts it right.
  after_update_commit -> { Rankings::RebuildJob.schedule! }, if: :saved_change_to_name?

  scope :named_like, ->(text) { where("teams.name ILIKE ?", "%#{sanitize_sql_like(text)}%") if text.present? }

  # The teams a player without one may ask to join; those that invited them stand apart.
  def self.to_join(user, search)
    where.not(id: user.team_memberships.where(status: "invited").select(:team_id))
      .named_like(search).order(:name).limit(LISTED).includes(memberships: :user)
  end

  # The page's address, made once from the name: a new name never breaks a link already shared.
  def to_param = slug

  def full? = members.count >= MAX_MEMBERS

  def owned_by?(user) = owner_id.present? && owner_id == user.id

  # The accepted places with their people, the captain first, then by who came first.
  def roster
    memberships.accepted.includes(user: WhoHelper::AVATAR).order(:created_at)
      .partition { |place| owned_by?(place.user) }.flatten
  end

  # Who takes over when the captain leaves: the oldest member who can sign in.
  def successor
    memberships.accepted.joins(:user).where(users: { blocked_at: nil }).where.not(user_id: owner_id)
      .order(:created_at).first&.user
  end

  # The captain left or was removed: the next one takes over, or the team goes with its last member.
  def hand_over!
    with_lock do
      heir = successor
      # Its logo and its banner are read one by one to go with it: the work, not an N+1.
      heir ? update!(owner: heir) : Prosopite.pause { destroy! }
    end
  end

  private

  def links_fit
    links.each do |key, url|
      errors.add(:base, :link_too_long, label: LINK_LABELS.fetch(key), count: LINK_MAX) if url.length > LINK_MAX
    end
  end

  # "Porto Grinders" gives porto-grinders, then porto-grinders-2, -3, … when taken.
  def assign_slug
    base = EventLink.tidy(name).presence || "team"
    taken = Team.where(slug: base).or(Team.where("slug LIKE ?", "#{base}-%")).pluck(:slug).to_set
    self.slug = taken.include?(base) ? (2..).lazy.map { |n| "#{base}-#{n}" }.find { |free| taken.exclude?(free) } : base
  end

  # The name as the accounts and the rankings keep it, so the Teams Rank says the new one at once.
  def rename_in_rankings
    users = User.where(id: memberships.accepted.select(:user_id))
    users.update_all(team: name) # rubocop:disable Rails/SkipsModelValidations -- a denormalised copy
    RankingContribution.where(player_id: Player.where(user_id: users.select(:id)).select(:id)).update_all(team: name) # rubocop:disable Rails/SkipsModelValidations
  end
end
