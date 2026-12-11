# frozen_string_literal: true

module EurostaffViewingHelper
  # Every TO a site admin may look as: [["Name · Country TO · Spain", role id], …], the Final TOs first.
  def eurostaff_view_as_options
    Euro::Role.active.includes(:user)
      .sort_by { |role| [Euro::Role::ROLES.index(role.role), role.country.to_s, role.user.name] }
      .map { |role| ["#{role.user.name} · #{role.label}", role.id] }
  end
end
