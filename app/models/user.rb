# frozen_string_literal: true

class User < ApplicationRecord # rubocop:disable Metrics/ClassLength
  include PictureLimits
  include ProfileLinks

  VISIBILITIES = %w[public participants private].freeze
  # Pronouns from a fixed list (2026-12-12), shown as a tag after the name in standings and tables.
  PRONOUNS = %w[he_him she_her they_them he_they she_they any].freeze
  HANDLE_FORMAT = /\A[a-z0-9-]{3,30}\z/
  AVATAR_TYPES = %w[image/jpeg image/png image/webp].freeze
  AVATAR_MAX_SIZE = 2.megabytes
  BANNER_MAX_SIZE = 4.megabytes
  HANDLE_TRIES = 3
  NAME_MAX = 100
  EMAIL_MAX = 254

  attribute :organizer, :boolean, default: false

  has_secure_password
  # The public sign-up's confirmation link; the e-mail in the payload voids the token if the address changes.
  generates_token_for :email_confirmation, expires_in: 2.days do
    email_address
  end
  # An e-mail change waits in unconfirmed_email until the link sent to the new address is opened.
  generates_token_for :email_change, expires_in: 2.days do
    unconfirmed_email
  end
  # The public sign-up asks for an unconfirmed account; the column default confirms every other creation (and the
  # fixtures). A plain nil would be dropped by the partial insert, so the column is forced into the INSERT.
  attribute :needs_confirmation, :boolean, default: false
  before_validation :assign_handle, on: :create, if: -> { handle.blank? }
  before_create :leave_unconfirmed, if: :needs_confirmation
  has_many :sessions, dependent: :destroy
  has_many :identities, dependent: :destroy
  has_one :cedhpt_link, dependent: :delete
  has_one_attached :avatar do |attachable|
    attachable.variant :thumb, resize_to_fill: [96, 96]
    attachable.variant :profile, resize_to_fill: [256, 256]
  end
  # The banner on top of the public profile; an organizer's is also behind their card on /organizers and their page.
  has_one_attached :banner do |attachable|
    attachable.variant :card, resize_to_fill: [800, 300]
    attachable.variant :wide, resize_to_fill: [1600, 400]
    # The cover of the profile, the whole width of the screen; upright for a phone.
    attachable.variant :cover, resize_to_limit: [2400, 1400]
    attachable.variant :cover_phone, resize_to_fill: [1000, 1050]
  end

  after_create :initialize_player, if: -> { !organizer }
  after_create :initialize_organizer, if: -> { organizer }
  # A new password drops an e-mail change still waiting for its link: someone else may have asked for it before the
  # owner got the account back. One asked for together with the new password stays.
  before_update -> { self.unconfirmed_email = nil },
                if: -> { password_digest_changed? && !unconfirmed_email_changed? }

  has_one :player, dependent: :nullify
  accepts_nested_attributes_for :player, update_only: true
  has_one :event_organizer, dependent: :nullify
  # A personal account that runs its events through a separate organizer account: the profile links to that
  # organizer ("Organizes as …"). Set with `rails grindin:organizes_as[player_email,organizer_email]` only.
  belongs_to :organizes_as, class_name: "EventOrganizer", optional: true
  has_many :event_staff, class_name: "EventStaff", dependent: :destroy
  has_many :judge_requests, dependent: :destroy
  has_many :judge_applications, dependent: :delete_all
  has_many :decks, dependent: :destroy
  has_many :event_invitations, dependent: :destroy
  has_many :notifications, dependent: :destroy
  has_many :push_subscriptions, dependent: :delete_all
  has_many :stream_kit_docks, class_name: "StreamKit::Dock", dependent: :delete_all
  has_many :stream_kit_pairings, class_name: "StreamKit::Pairing", dependent: :delete_all
  has_many :saved_events, dependent: :delete_all
  has_many :saved_circuits, dependent: :delete_all
  has_many :posts, dependent: :destroy
  has_many :post_likes, dependent: :destroy
  has_many :post_reports, dependent: :destroy
  has_many :follows, foreign_key: :follower_id, dependent: :destroy, inverse_of: :follower
  has_many :followed_users, through: :follows, source: :followed
  has_many :followings, class_name: "Follow", foreign_key: :followed_id, dependent: :destroy, inverse_of: :followed
  has_many :followers, through: :followings, source: :follower
  has_many :team_memberships, dependent: :destroy
  has_many :owned_teams, class_name: "Team", foreign_key: :owner_id, dependent: :nullify, inverse_of: :owner

  # What the social feed shows this account by default.
  FEED_SCOPES = %w[everyone following].freeze
  validates :feed_scope, inclusion: { in: FEED_SCOPES }

  # A name or a profile made private changes on a stream at once.
  after_update_commit -> { StreamKit.event_changed(player&.event_participations&.select(:event_id)) },
                      if: -> { saved_change_to_visibility? || saved_change_to_name? || saved_change_to_country? }

  # Every session, the docks in OBS, and the phone notices of every device.
  def sign_out_everywhere!
    sessions.destroy_all
    end_stream_docks!
    push_subscriptions.delete_all
  end

  # The docks signed in, and a phone's yes that no dock has collected yet.
  def end_stream_docks!
    stream_kit_docks.delete_all
    stream_kit_pairings.delete_all
  end

  def following?(user) = follows.exists?(followed_id: user.id)

  normalizes :email_address, with: ->(e) { e.strip.downcase }
  normalizes :country, with: ->(c) { c.strip.upcase.presence }
  normalizes :team, with: ->(t) { t.strip.presence }
  normalizes :pronouns, with: ->(value) { value.presence }

  # "@Joao Silva", as people type it, is joao-silva; what has no letters to keep stays, to be refused.
  def self.tidy_handle(text)
    text = text.to_s.strip.delete_prefix("@")
    text.match?(HANDLE_FORMAT) ? text : text.parameterize.tr("_", "-").presence || text
  end

  validates :password, length: { minimum: 8 }, allow_nil: true
  validates :email_address, presence: true, uniqueness: true
  validates :email_address, format: { with: URI::MailTo::EMAIL_REGEXP }, allow_blank: true
  validates :name, presence: true
  # Checked when they change, so an account from before the limits keeps working.
  validates :name, length: { maximum: NAME_MAX }, if: :will_save_change_to_name?
  validates :email_address, length: { maximum: EMAIL_MAX }, if: :will_save_change_to_email_address?
  validates :unconfirmed_email, length: { maximum: EMAIL_MAX }, if: :will_save_change_to_unconfirmed_email?
  validates :handle, format: { with: HANDLE_FORMAT }, uniqueness: true, allow_nil: true
  validates :handle, presence: true, unless: :anonymized?
  validates :visibility, inclusion: { in: VISIBILITIES }
  validates :country, format: { with: /\A[A-Z]{2}\z/ }, allow_nil: true
  validates :bio, length: { maximum: 500 }
  validates :team, length: { maximum: 30 }
  validates :pronouns, inclusion: { in: PRONOUNS }, allow_nil: true
  validate :avatar_type_and_size
  validate :banner_type_and_size
  limits_pixels_of :avatar, :banner

  # The banner and where it sits on the profile, saved together (Adjust banner). A place belongs to one picture (its
  # key): the next picture starts from the automatic cut.
  def save_banner(place:, file: nil)
    self.banner = file if file
    self.banner_position = place&.merge("key" => banner.blob.key)
    save
  end

  # The place the person gave the banner they have now, or nil.
  def banner_place
    return unless banner_position && banner.attached? && banner_position["key"] == banner.blob.key

    BannerPosition.new(banner_position)
  end

  # The pronoun tag in the page's language ("she/her", "ela/dela"), nil when none was picked.
  def pronoun_label
    I18n.t("pronouns.#{pronouns}") if pronouns
  end

  # Teams already in use, for the account form's autocomplete.
  # The team as an event's lists show it beside the name (shared/_who): the person's switch on the account's Team page,
  # and never more than a public profile already tells.
  def team_beside_name = (team if show_team? && visibility == "public")

  # The accepted membership, whose team's name is on users.team.
  def team_membership
    team_memberships.accepted.includes(:team).first
  end

  # A retry has to wrap the whole save (callbacks run inside it), so these override save itself.
  def save(**) # rubocop:disable Rails/ActiveRecordOverride
    with_handle_retry { super }
  end

  def save!(**)
    with_handle_retry { super }
  end

  def anonymized?
    anonymized_at.present?
  end

  # Judge profile (2026-12-09): approved by a site admin (Judges::Approve), never self-granted.
  def judge? = judge_since.present?

  # What /p/:handle opens on for a judge who shows both views (their choice on the account).
  def judge_view_first? = Features.on?(:judges) && judge? && judge_public? && judge_first?

  def latest_judge_request = judge_requests.order(created_at: :desc).first

  # When a declined user may ask again (nil: now).
  def judge_request_allowed_at
    declined_at = latest_judge_request&.declined_at
    allowed_at = declined_at && (declined_at + JudgeRequest::WAIT)
    allowed_at if allowed_at&.future?
  end

  # Unlinking a sign-in must leave a way in: a password the user chose, or another linked identity.
  def can_unlink_identity?
    password_set || identities.size > 1
  end

  # public: anyone; participants: the user or a signed-in player of one of their events; private: the user only.
  def profile_visible_to?(viewer)
    return false if anonymized?
    return true if visibility == "public"
    return false if viewer.nil?
    return true if viewer.id == id

    visibility == "participants" && shares_event_with?(viewer)
  end

  def unread_notifications_count
    notifications.unread.count
  end

  # Confirmed by default (OAuth with a verified e-mail, organizer-added, existing accounts); only the public
  # sign-up creates an unconfirmed account, which cannot sign in with a password until its link is opened.
  def confirmed? = confirmed_at.present?

  # Blocked by an admin (/admin/accounts): no sign-in until unblocked.
  def blocked? = blocked_at.present?

  def confirm!
    update_column(:confirmed_at, Time.current) unless confirmed? # rubocop:disable Rails/SkipsModelValidations -- a stamp
  end

  # The confirmed new address replaces the old one (refused if another account took it meanwhile).
  def apply_email_change!
    transaction do
      WaitlistSignup.move(from: email_address, to: unconfirmed_email)
      update!(email_address: unconfirmed_email, unconfirmed_email: nil)
    end
  end

  def display_name
    anonymized? ? I18n.t("accounts.removed_player") : name
  end

  # Every account gets its own player with an opaque random key (never derived from the e-mail or name).
  def initialize_player
    return if player

    self.player = Player.create!(key: Player.new_key)
  end

  def leave_unconfirmed
    self.confirmed_at = nil
    confirmed_at_will_change!
  end

  def initialize_organizer
    EventOrganizer.create!(user: self)
  end

  def organizer?(event = nil)
    return false if event_organizer.nil? || event_organizer.suspended?

    event.blank? || event_organizer.events.include?(event)
  end

  # "organizer" for the event's owner, else the staff row's role, else nil.
  def staff_role_for(event)
    return (event.event_organizer.suspended? ? nil : "organizer") if event.event_organizer&.user_id == id

    event_staff.find_by(event: event)&.role
  end

  # Owns events or works at least one as staff: may enter the organizer area.
  def staff?
    organizer? || event_staff.exists?
  end

  def player?(event = nil)
    player.present? && (event.blank? || player.events.include?(event))
  end

  private

  # "Fábio Batista" -> "fabio-batista", then "fabio-batista-2", "-3"... until no other user has it.
  # The name as a handle, with -2, -3, … when taken (one query); handles that lost a race are skipped.
  def assign_handle
    base = handle_base
    taken = User.where(handle: base).or(User.where("handle LIKE ?", "#{base}-%")).pluck(:handle).to_set
    self.handle = first_free_handle(base, taken.merge(@lost_handles.to_a))
    @handle_generated = true
  end

  def handle_base
    base = name.to_s.parameterize.tr("_", "-").first(26).delete_suffix("-")
    base.length < 3 ? "player" : base
  end

  def first_free_handle(base, taken)
    return base unless taken.include?(base)

    (2..).lazy.map { |n| "#{base}-#{n}" }.find { |candidate| taken.exclude?(candidate) }
  end

  # Two sign-ups with the same name can both pass validation; the one whose insert hits the unique
  # index retries with the next suffix, at most HANDLE_TRIES times. The savepoint keeps an outer
  # transaction usable after the failed insert.
  def with_handle_retry(&block)
    return yield unless new_record?

    tries = 0
    begin
      self.class.transaction(requires_new: true, &block)
    rescue ActiveRecord::RecordNotUnique => e
      raise unless @handle_generated && e.message.include?("index_users_on_handle") && (tries += 1) < HANDLE_TRIES

      (@lost_handles ||= []) << handle
      self.handle = nil
      retry
    end
  end

  # The key, or the key with a random suffix when another player already holds it.

  def shares_event_with?(other)
    events_of = ->(user) { EventParticipant.joins(:player).where(players: { user_id: user.id }).select(:event_id) }
    events_of.call(other).exists?(event_id: events_of.call(self))
  end

  def avatar_type_and_size
    return unless avatar.attached?

    errors.add(:avatar, :content_type) unless AVATAR_TYPES.include?(avatar.blob.content_type)
    errors.add(:avatar, :too_big) if avatar.blob.byte_size > AVATAR_MAX_SIZE
  end

  def banner_type_and_size
    return unless banner.attached?

    errors.add(:banner, :content_type) unless AVATAR_TYPES.include?(banner.blob.content_type)
    errors.add(:banner, :too_big) if banner.blob.byte_size > BANNER_MAX_SIZE
  end
end
