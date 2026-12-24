# frozen_string_literal: true

# Someone asking to organise while organising is by invitation. The e-mail is stored lower-case, once.
# An admin approves (needs an account with that e-mail) or declines it on /admin/organizers (M13 D17).
class WaitlistSignup < ApplicationRecord
  KINDS = %w[independent_to store community other].freeze
  EVENTS_PER_MONTH = %w[1_2 3_5 6_10 more].freeze
  PLAYERS_PER_EVENT = %w[up_to_16 16_32 32_64 more].freeze
  DESCRIPTION_LENGTH = 30..1000

  belongs_to :approved_by, class_name: "User", optional: true

  normalizes :name, with: ->(name) { name.squish }
  normalizes :email, with: ->(email) { email.strip.downcase }
  normalizes :description, with: ->(text) { text.strip }

  validates :name, presence: true, length: { maximum: 100 }
  validates :email, presence: true, length: { maximum: 254 }, format: { with: URI::MailTo::EMAIL_REGEXP },
                    uniqueness: { case_sensitive: false }
  # Asked on the landing's form since 2026-12-08 (phase 1: the admin picks organisers knowing who they are), checked
  # in its :request context (WaitlistSignupsController); older requests have none.
  with_options on: :request do
    validates :kind, inclusion: { in: KINDS }
    validates :events_per_month, inclusion: { in: EVENTS_PER_MONTH }
    validates :players_per_event, inclusion: { in: PLAYERS_PER_EVENT }
    validates :description, length: { in: DESCRIPTION_LENGTH }
  end

  scope :pending, -> { where(approved_at: nil, declined_at: nil) }
  scope :approved, -> { where.not(approved_at: nil) }
  scope :declined, -> { where.not(declined_at: nil) }

  # The account signed up with this e-mail, if any.
  def user = User.find_by(email_address: email)

  def pending? = approved_at.nil? && declined_at.nil?

  # Only an account whose e-mail was confirmed. The list passes the account it already loaded, so the rows cost no
  # query each.
  def approvable?(account = user) = pending? && account.present? && account.confirmed?
end
