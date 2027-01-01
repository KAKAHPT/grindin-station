# frozen_string_literal: true

# Someone asking to organize, by approval. The e-mail is the account's, stored lower-case, once; requests from before
# 2027 came from a waiting list on the home page, where an account was not needed.
# An admin approves (needs an account with that e-mail) or declines it on /admin/organizers (M13 D17).
class WaitlistSignup < ApplicationRecord
  KINDS = %w[independent_to store community other].freeze
  EVENTS_PER_MONTH = %w[1_2 3_5 6_10 more].freeze
  PLAYERS_PER_EVENT = %w[up_to_16 16_32 32_64 more].freeze
  DESCRIPTION_LENGTH = 30..1000
  NAME_MAX = 100
  # After a no, one can ask again once this is over.
  WAIT = 30.days

  belongs_to :approved_by, class_name: "User", optional: true

  normalizes :name, with: ->(name) { name.squish }
  normalizes :email, with: ->(email) { email.strip.downcase }
  normalizes :description, with: ->(text) { text.strip }

  validates :name, presence: true, length: { maximum: NAME_MAX }
  validates :email, presence: true, length: { maximum: 254 }, format: { with: URI::MailTo::EMAIL_REGEXP },
                    uniqueness: { case_sensitive: false }
  # The answers asked for since 2026-12-08, checked in the :request context (#ask); older requests have none.
  with_options on: :request do
    validates :kind, inclusion: { in: KINDS }
    validates :events_per_month, inclusion: { in: EVENTS_PER_MONTH }
    validates :players_per_event, inclusion: { in: PLAYERS_PER_EVENT }
    validates :description, length: { in: DESCRIPTION_LENGTH }
  end

  scope :pending, -> { where(approved_at: nil, declined_at: nil) }
  scope :approved, -> { where.not(approved_at: nil) }
  scope :declined, -> { where.not(declined_at: nil) }

  def self.of(user) = find_by(email: user.email_address)

  # The account's e-mail changes: its request goes along, in place of one sent from the new address before.
  def self.move(from:, to:)
    request = find_by(email: from) or return
    where(email: to).where.not(id: request.id).delete_all
    request.update!(email: to)
  end

  # The account's request, sent now or again after a no: one row, as new. False when an answer is missing.
  def ask(user, answers)
    assign_attributes(name: user.name.first(NAME_MAX), email: user.email_address, created_at: Time.current,
                      approved_at: nil, approved_by: nil, declined_at: nil, **answers)
    save(context: :request)
  end

  # The day a declined one can be sent again; nil once it can.
  def ask_again_at
    at = declined_at && (declined_at + WAIT).beginning_of_day
    at if at&.future?
  end

  # The account signed up with this e-mail, if any.
  def user = User.find_by(email_address: email)

  def pending? = approved_at.nil? && declined_at.nil?

  # Only an account whose e-mail was confirmed. The list passes the account it already loaded, so the rows cost no
  # query each.
  def approvable?(account = user) = pending? && account.present? && account.confirmed?
end
