# frozen_string_literal: true

module Euro
  # Who may do what in the championship. One person may hold several roles; they act in one at a time (the highest
  # unless they picked another of their own). A site admin without a role acts as the Final TO and is never limited
  # by the permission switches.
  class Access
    attr_reader :user, :roles, :role

    def initialize(user, acting_as: nil)
      @user = user
      @roles = Role.for(user)
      @role = @roles.find { |role| role.id == acting_as } || @roles.first
    end

    def site_admin? = user&.admin? || false
    def staff? = site_admin? || role.present?
    def final? = role ? role.final_to? : site_admin?
    def country_to? = role&.country_to? || false
    def regional_to? = role&.regional_to? || false

    def can?(action, subject = nil)
      case action
      when :admin, :give_final_role then site_admin?
      when :manage_roles then site_admin? || final_with?(:final_to_manages_roles)
      when :add_regional then can?(:manage_roles) || (country_to? && Permissions.on?(:country_tos_add_regionals))
      when :remove_role then remove?(subject)
      when :edit_page then site_admin? || final_with?(:final_to_edits_page)
      when :change_seats then site_admin? || final_with?(:final_to_changes_seats)
      else raise ArgumentError, "unknown action #{action.inspect}"
      end
    end

    private

    def final_with?(switch) = final? && Permissions.on?(switch)

    def remove?(target)
      return true if site_admin?
      return false if target.final_to?
      return true if final_with?(:final_to_manages_roles)

      country_to? && target.parent_id == role.id && Permissions.on?(:country_tos_add_regionals)
    end
  end
end
