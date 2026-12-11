# frozen_string_literal: true

module Euro
  # Who may do what in the championship. One person may hold several roles; they act in one at a time (the highest
  # unless they picked another of their own). A site admin without a role acts as the Final TO and is never limited
  # by the permission switches. A site admin who also holds a role uses one profile at a time: the site admin's
  # (acting_as "admin", or nothing picked yet) or one of their own roles (then they are that role and no more).
  # A site admin may also look at Eurostaff as one TO sees it (viewing_as, a role's id):
  # then this object is that TO's, with no admin reach, and the controllers refuse every change.
  class Access
    # What a Final TO may do while its switch is on.
    # News: a TO with its switch writes (write_news); the Country Host TO publishes their own (publish_own_news);
    # a site admin publishes anyone's and approves the country TOs' (publish_news, nobody else).
    # What the Country Host TO and the country TOs both may do, each under their own switch.
    SHARED_SWITCHES = { add_regional: %i[final_to_manages_roles country_tos_add_regionals],
                        write_news: %i[final_to_publishes_news country_tos_write_news] }.freeze
    FINAL_SWITCHES = { manage_roles: :final_to_manages_roles, edit_page: :final_to_edits_page,
                       change_seats: :final_to_changes_seats, publish_own_news: :final_to_publishes_news }.freeze
    ACTIONS = (%i[admin give_final_role add_regional remove_role write_news publish_news] + FINAL_SWITCHES.keys).freeze

    ADMIN = "admin"

    attr_reader :user, :roles, :role, :viewed

    def initialize(user, acting_as: nil, viewing_as: nil)
      @user = user
      @viewed = viewed_role(viewing_as)
      @roles = @viewed ? [@viewed] : Role.for(user)
      picked = @roles.find { |role| role.id == acting_as }
      @role = picked || @roles.first
      @as_role = picked.present?
      @picked = @as_role || acting_as == ADMIN
    end

    # A site admin who holds a role and has not said yet which profile to use.
    def profile_to_choose? = !viewing? && !@picked && admin? && roles.any?
    # The profiles this person may use: the site admin's (an admin's) and their own roles.
    def profiles = (admin? ? [ADMIN] : []) + roles

    # Looking through a TO's eyes: read only.
    def viewing? = viewed.present?
    def site_admin? = !viewing? && !@as_role && admin?
    def staff? = site_admin? || role.present?
    # A site admin manages everything, whatever role they also hold.
    def final? = site_admin? || role&.final_to? || false
    def country_to? = role&.country_to? || false
    def regional_to? = role&.regional_to? || false

    def can?(action, subject = nil)
      raise ArgumentError, "unknown action #{action.inspect}" unless ACTIONS.include?(action)
      return true if site_admin?
      return final_with?(FINAL_SWITCHES[action]) if FINAL_SWITCHES.key?(action)

      if SHARED_SWITCHES.key?(action)
        final_switch, country_switch = SHARED_SWITCHES[action]
        return final_with?(final_switch) || country_with?(country_switch)
      end
      action == :remove_role && remove?(subject)
    end

    private

    def admin? = user&.admin? || false

    # The TO a site admin looks as: someone else's active role that opens something for its own holder. Their own
    # role is never looked at, it is acted in.
    def viewed_role(id)
      return if id.blank? || !admin?

      role = Role.active.find_by(id: id)
      role if role && role.user_id != user.id && Role.for(role.user).include?(role)
    end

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
