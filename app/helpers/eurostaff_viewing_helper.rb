# frozen_string_literal: true

module EurostaffViewingHelper
  # Every other TO a site admin may look as: [["Name · Country TO · Spain", role id], …], the Final TOs first.
  # Never the admin's own roles: those are theirs to act in, not to look at.
  def eurostaff_view_as_options
    others = Euro::Role.active.where.not(user_id: current_user.id).includes(:user)
    sorted = others.sort_by { |role| eurostaff_view_as_order(role) }
    sorted.map { |role| ["#{role.user.name} · #{role.label}", role.id] }
  end

  def eurostaff_view_as_order(role) = [Euro::Role::ROLES.index(role.role), role.country.to_s, role.user.name]

  # The viewer's own profiles: [["Site admin", "admin"], ["Country TO · Italy", role id], …].
  def eurostaff_profile_options
    access.profiles.map { |profile| [eurostaff_profile_label(profile), eurostaff_profile_value(profile)] }
  end

  def eurostaff_profile_label(profile) = profile.is_a?(Euro::Role) ? profile.label : t("euro.roles.site_admin")
  def eurostaff_profile_value(profile) = profile.is_a?(Euro::Role) ? profile.id : profile

  # The profile in use, as the switch's value.
  def eurostaff_profile_id = access.site_admin? ? Euro::Access::ADMIN : access.role&.id
end
