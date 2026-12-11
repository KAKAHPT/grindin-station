# frozen_string_literal: true

module Euro
  # Who is what in the championship: the Final TO, one country TO per country, and the regional TOs each country
  # TO adds under them. A removed role keeps its row (`removed_at`), so its history stays.
  class Role < ApplicationRecord
    ROLES = %w[final_to country_to regional_to].freeze

    belongs_to :user
    belongs_to :event_organizer, optional: true
    belongs_to :parent, class_name: "Euro::Role", optional: true
    belongs_to :added_by, class_name: "User", optional: true
    has_many :circuit_events, class_name: "Euro::Event", dependent: :restrict_with_error
    has_many :regionals, class_name: "Euro::Role", foreign_key: :parent_id, inverse_of: :parent,
                         dependent: :restrict_with_error

    scope :active, -> { where(removed_at: nil) }
    scope :final_tos, -> { where(role: "final_to") }
    scope :country_tos, -> { where(role: "country_to") }
    scope :regional_tos, -> { where(role: "regional_to") }

    before_validation :tidy

    validates :role, inclusion: { in: ROLES }
    validates :country, format: { with: /\A[A-Z]{2}\z/ }, unless: :final_to?
    validates :event_organizer, presence: true, unless: :final_to?
    validates :tickets, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
    validate :one_country_to_per_country, if: :country_to?
    validate :parent_is_the_country_to, if: :regional_to?
    validates :region, length: { maximum: 60 }
    validate :not_given_twice
    validate :organizer_not_suspended, on: :create

    # A person's roles, the highest first. A role held through a suspended organizer opens nothing until the
    # organizer is restored; nor does the Final role of a person whose organizer account is suspended.
    def self.for(user)
      return [] unless user

      suspended = user.event_organizer&.suspended?
      active.where(user: user).includes(:event_organizer)
        .reject { |role| suspended || role.event_organizer&.suspended? }
        .sort_by { |role| [ROLES.index(role.role), role.country.to_s] }
    end

    # A list of roles for a page: Final TOs, then country TOs, then regional TOs, by country and name.
    # [["ES", role or nil], …]: the given countries and every country with a TO, each with its country TO.
    def self.country_rows(codes)
      tos = active.country_tos.includes(:user).index_by(&:country)
      (codes | tos.keys).map { |code| [code, tos[code]] }
    end

    def self.listed(scope)
      scope.includes(:user, parent: :user)
        .sort_by { |role| [ROLES.index(role.role), role.country.to_s, role.user.name] }
    end

    ROLES.each { |name| define_method(:"#{name}?") { role == name } }

    def active? = removed_at.nil?

    # "Country TO · Spain", "Regional TO · Catalunya", "Final TO".
    def label
      place = regional_to? ? region.presence || country_name : country_name
      [I18n.t("euro.roles.#{role}"), (place unless final_to?)].compact.join(" · ")
    end

    def country_name
      I18n.t("profiles.countries.#{country}", default: country.to_s)
    end

    private

    def tidy
      self.country = final_to? ? nil : country.to_s.strip.upcase.presence
      self.region = regional_to? ? region.to_s.strip.presence : nil
      tidy_links
    end

    def tidy_links
      self.parent = nil unless regional_to?
      self.event_organizer = nil if final_to?
    end

    def others = self.class.active.where.not(id: id)

    # A role given through a suspended organizer would open nothing, without a word to whoever gave it.
    def organizer_not_suspended
      errors.add(:event_organizer, :suspended) if event_organizer&.suspended?
    end

    def one_country_to_per_country
      errors.add(:country, :taken) if active? && others.country_tos.exists?(country: country)
    end

    def parent_is_the_country_to
      return errors.add(:parent, :blank) unless parent
      return errors.add(:parent, :invalid) unless parent.country_to? && parent.active?

      errors.add(:parent, :other_country) if parent.country != country
    end

    def not_given_twice
      errors.add(:role, :taken) if active? && others.exists?(user_id: user_id, role: role, country: country)
    end
  end
end
