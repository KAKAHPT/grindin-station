# frozen_string_literal: true

# A team of players (the rankings' Teams tab counts its five best contributions). Created by a player, its captain (the
# owner): accepts join requests, invites and removes players, up to MAX_MEMBERS accepted members.
class Team < ApplicationRecord
  MAX_MEMBERS = 5
  # The teams listed at a time to whoever has none; more are found by name.
  LISTED = 20

  belongs_to :owner, class_name: "User", optional: true
  has_many :memberships, class_name: "TeamMembership", dependent: :destroy
  has_many :members, -> { merge(TeamMembership.accepted) }, through: :memberships, source: :user

  normalizes :name, with: ->(name) { name.strip.squeeze(" ") }
  validates :name, presence: true, length: { maximum: 30 }, uniqueness: { case_sensitive: false }

  scope :named_like, ->(text) { where("teams.name ILIKE ?", "%#{sanitize_sql_like(text)}%") if text.present? }

  # The teams a player without one may ask to join; those that invited them stand apart.
  def self.to_join(user, search)
    where.not(id: user.team_memberships.where(status: "invited").select(:team_id))
      .named_like(search).order(:name).limit(LISTED).includes(memberships: :user)
  end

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
      heir ? update!(owner: heir) : destroy!
    end
  end
end
