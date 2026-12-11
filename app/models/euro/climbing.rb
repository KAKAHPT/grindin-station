# frozen_string_literal: true

module Euro
  # A request that climbs the chain (more tickets, replacing a qualified player): asked by a TO, it waits for the
  # country TO above a regional TO, then for the Final TO. The model has `role`, `state` and `state_since`.
  module Climbing
    extend ActiveSupport::Concern

    OPEN = %w[with_country with_final].freeze

    included do
      belongs_to :role
      belongs_to :decided_by, class_name: "User", optional: true
      has_many :messages, as: :subject, class_name: "Euro::Message", dependent: :destroy

      scope :open, -> { where(state: OPEN) }
      validates :state, inclusion: { in: ->(record) { record.class::STATES } }
    end

    def with_country? = state == "with_country"
    def with_final? = state == "with_final"
    def open? = OPEN.include?(state)

    # Who has to answer it now: the country TO's role, :final, or nil once it is closed.
    def holder
      return role.parent if with_country?

      :final if with_final?
    end
  end
end
