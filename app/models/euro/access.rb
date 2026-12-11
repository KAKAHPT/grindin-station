# frozen_string_literal: true

module Euro
  # Who may do what in the championship. One person may hold several roles; they act in one at a time (the highest
  # unless they picked another of their own). A site admin without a role acts as the Final TO and is never limited
  # by the permission switches.
  class Access
    # What a Final TO may do while its switch is on.
    FINAL_SWITCHES = { manage_roles: :final_to_manages_roles, edit_page: :final_to_edits_page,
                       change_seats: :final_to_changes_seats, publish_news: :final_to_publishes_news }.freeze
    ACTIONS = (%i[admin give_final_role add_regional remove_role] + FINAL_SWITCHES.keys).freeze

    attr_reader :user, :roles, :role

    def initialize(user, acting_as: nil)
      @user = user
      @roles = Role.for(user)
      @role = @roles.find { |role| role.id == acting_as } || @roles.first
    end

    def site_admin? = user&.admin? || false
    def staff? = site_admin? || role.present?
    # A site admin manages everything, whatever role they also hold.
    def final? = site_admin? || role&.final_to? || false
    def country_to? = role&.country_to? || false
    def regional_to? = role&.regional_to? || false

    def can?(action, subject = nil)
      raise ArgumentError, "unknown action #{action.inspect}" unless ACTIONS.include?(action)
      return true if site_admin?
      return final_with?(FINAL_SWITCHES[action]) if FINAL_SWITCHES.key?(action)

      case action
      when :add_regional then final_with?(:final_to_manages_roles) || country_with?(:country_tos_add_regionals)
      when :remove_role then remove?(subject)
      else false
      end
    end

    private

    def final_with?(switch) = final? && Permissions.on?(switch)
    def country_with?(switch) = country_to? && Permissions.on?(switch)

    # A Final TO is only ever removed by a site admin; a country TO removes the regional TOs under them.
    def remove?(target)
      return false if target.nil? || target.final_to?

      return true if final_with?(:final_to_manages_roles)

      target.parent_id == role&.id && country_with?(:country_tos_add_regionals)
    end
  end
end
