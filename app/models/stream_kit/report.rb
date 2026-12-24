# frozen_string_literal: true

module StreamKit
  # A problem sent from the dock ("Report"): every admin hears of it under the bell and finds it in Admin → Stream Kit.
  # What the person typed is only ever shown as text.
  class Report < ApplicationRecord
    KINDS = %w[players graphics clock casters sign_in other].freeze
    BODY_MAX = 1000

    belongs_to :kit, class_name: "StreamKit::Kit"
    belongs_to :user, optional: true
    belongs_to :event, optional: true
    belongs_to :solved_by, class_name: "User", optional: true

    scope :open, -> { where(solved_at: nil) }

    normalizes :body, with: ->(text) { text.strip.presence }
    validates :kind, inclusion: { in: KINDS }
    validates :body, length: { maximum: BODY_MAX }

    after_create_commit { Notify.create_for(User.where(admin: true).ids, kind: "stream_kit_report", subject: self) }

    def solved? = solved_at.present?

    def solve!(by) = solved? || update!(solved_at: Time.current, solved_by: by)
  end
end
