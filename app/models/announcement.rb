# frozen_string_literal: true

# What a site admin tells everybody, the organizers or the players (Admin → Notices, owner, 2026-12-26): one notice
# under the bell (place "bell", sent by Announcements::Send), or a strip at the top of every page (place "top") from
# starts_at to ends_at, in one of three kinds, each with its colour. For the organizers it can be for one alone
# (recipient, owner, 2026-12-28).
class Announcement < ApplicationRecord
  PLACES = %w[top bell].freeze
  AUDIENCES = %w[everyone organizers players].freeze
  # The most pressing first: only one strip shows at a time.
  KINDS = %w[urgent warn good].freeze
  LANGUAGES = %w[en pt es].freeze
  BODY_MAX = 200

  belongs_to :sent_by, class_name: "User", optional: true
  belongs_to :recipient, class_name: "User", optional: true

  before_validation { self.recipient_id = nil unless audience == "organizers" }

  normalizes :body_en, :body_pt, :body_es, with: ->(text) { text.squish.presence }
  normalizes :link, with: ->(link) { WebAddress.tidy(link) }

  validates :place, inclusion: { in: PLACES }
  validates :audience, inclusion: { in: AUDIENCES }
  validates :body_en, presence: true
  validates :body_en, :body_pt, :body_es, length: { maximum: BODY_MAX }
  validates :link, length: { maximum: 500 }
  validate :link_is_a_web_address
  validate :recipient_has_access, on: :create, if: :recipient_id
  with_options if: :top? do
    validates :kind, inclusion: { in: KINDS }
    validates :starts_at, :ends_at, presence: true
    validate :ends_after_it_starts, on: :create
  end

  scope :top, -> { where(place: "top") }
  scope :showing, lambda {
    now = Time.current
    top.where(taken_down_at: nil, starts_at: ..now).where("ends_at > ?", now)
  }

  def top? = place == "top"

  # The reader's language, or English.
  def body = self["body_#{I18n.locale}"] || body_en

  # Showing now or still to show: it can be taken down.
  def standing? = top? && taken_down_at.nil? && ends_at.future?

  def for?(user)
    case audience
    when "everyone" then true
    when "organizers" then user.present? && user.organizer? && [nil, user.id].include?(recipient_id)
    else user.present? && self.class.recipients("players").exists?(user.id)
    end
  end

  # The accounts this notice is for.
  def recipients
    users = self.class.recipients(audience)
    recipient_id ? users.where(id: recipient_id) : users
  end

  # The one organizer it is for, or nil.
  def recipient_name = recipient && (recipient.event_organizer || recipient).name

  # The strip this reader (nil = a visitor) sees now, without those they closed (ids).
  def self.shown_to(user, closed: [])
    showing.where.not(id: closed).sort_by { |notice| [KINDS.index(notice.kind), -notice.created_at.to_f] }
      .find { |notice| notice.for?(user) }
  end

  # The accounts a notice under the bell reaches: those that can sign in; organizers with access; players registered in
  # an event at least once.
  def self.recipients(audience)
    users = User.where(anonymized_at: nil, blocked_at: nil).where.not(confirmed_at: nil)
    case audience
    when "organizers" then users.where(id: EventOrganizer.where(suspended_at: nil).select(:user_id))
    when "players" then users.where(id: Player.where(id: EventParticipant.select(:player_id)).select(:user_id))
    else users
    end
  end

  private

  def recipient_has_access
    errors.add(:recipient_id, :no_access) unless recipients.exists?
  end

  def ends_after_it_starts
    return if starts_at.nil? || ends_at.nil?

    if ends_at <= starts_at then errors.add(:ends_at, :before_start)
    elsif ends_at.past? then errors.add(:ends_at, :past)
    end
  end

  def link_is_a_web_address
    return if link.nil?

    uri = URI.parse(link)
    errors.add(:link, :web_address) unless uri.is_a?(URI::HTTP) && uri.host.present?
  rescue URI::InvalidURIError
    errors.add(:link, :web_address)
  end
end
