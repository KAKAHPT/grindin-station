# frozen_string_literal: true

# The championship's tree (Eurostaff and Admin Euro): its menu entries and the links that give a role from a line.
module EuroOrganizationHelper
  # Where a role under this line is given, or nil when the viewer may not give it. On Admin Euro (admin: true)
  # every role is given on its Roles page; in Eurostaff on Team, by whoever Team lets.
  def euro_org_add_path(kind, admin:, country: nil, parent: nil)
    answers = { role: kind, country: country, parent_id: parent&.id }.compact
    return admin_euro_roles_path(role: answers) if admin

    eurostaff_team_path(member: answers) if euro_org_adds?(kind, parent)
  end

  # "Give country TO" on the line of a country that has none (Tickets, Overview): the Team form filled with the
  # country, only for whoever gives roles (owner, 2026-12-11: such a line gave no way to name one).
  def euro_give_country_to(code)
    path = euro_org_add_path("country_to", admin: false, country: code)
    if path
      link_to(t("euro.organization.give_country_to"), path, class: "eo-btn eo-btn-w eo-btn-s",
                                                            data: { org_add: "country_to" })
    end
  end

  # Who is in the championship: the people (Team) and how they stand under one another (Organization).
  def eurostaff_people_sections
    [eurostaff_section("team", eurostaff_team_path, "users-three"),
     eurostaff_section("organization", eurostaff_organization_path, "tree-structure")]
  end

  def euro_org_initials(user) = user.name.split.first(2).pluck(0).join.upcase

  private

  # Whoever manages roles gives any; a country TO only regional TOs under themselves.
  def euro_org_adds?(kind, parent)
    return access.can?(:manage_roles) if kind == "country_to"

    access.can?(:manage_roles) || (parent == access.role && access.can?(:add_regional))
  end
end
