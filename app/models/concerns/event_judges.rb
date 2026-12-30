# frozen_string_literal: true

# An event's judges on its public page, and whether it still takes applications from others (module judges).
module EventJudges
  extend ActiveSupport::Concern

  JUDGES_WANTED = 1..20
  JUDGES_OFFER = 300

  included do
    has_many :judge_applications, dependent: :delete_all

    normalizes :judges_offer, with: ->(text) { text.gsub("\r\n", "\n").strip.presence }
    before_validation :drop_hidden_judges_wanted, unless: :accepting_judges?
    validates :judges_wanted, numericality: { only_integer: true, in: JUDGES_WANTED }, allow_nil: true,
                              if: :judges_wanted_changed?
    validates :judges_offer, length: { maximum: JUDGES_OFFER }
  end

  # Before a tournament starts, and in a league also while it is played.
  def takes_judges?
    Features.on?(:judges) && accepting_judges? && judges_time? && judges_missing != 0
  end

  # How many the organizer still looks for; nil when they said no number.
  def judges_missing
    judges_wanted && [judges_wanted - event_staff.judges.count, 0].max
  end

  # The judges anybody may see, the head judge first: never somebody whose profile is private.
  def public_judges
    event_staff.judges.joins(:user).where(users: { anonymized_at: nil, blocked_at: nil })
      .where.not(users: { visibility: "private" })
      .preload(user: { avatar_attachment: { blob: { variant_records: { image_attachment: :blob } } } })
      .order(head_judge: :desc, created_at: :asc)
  end

  # Until the event is over or canceled its owner may accept whoever applied.
  def answers_judges? = !canceled? && !over?

  private

  # With applications off the form hides the number: one that cannot be is dropped, never a reason not to save.
  def drop_hidden_judges_wanted
    self.judges_wanted = nil unless judges_wanted.nil? || JUDGES_WANTED.cover?(judges_wanted)
  end

  def judges_time?
    !over? && (registration_open? || registration_closed? || (is_a?(League) && play?))
  end
end
