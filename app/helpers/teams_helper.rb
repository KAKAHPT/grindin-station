# frozen_string_literal: true

# A team's people on the account's Team page and in the window of a profile.
module TeamsHelper
  # The line under a member's name: Captain, then the country.
  def team_member_line(team, user)
    country = country_name(user.country) if user.country.present?
    [(t("teams.captain") if team.owned_by?(user)), country].compact.join(" · ")
  end

  # Only a public profile is named to who is not in the team.
  def team_names_shown?(team, viewer) = viewer.present? && team.memberships.accepted.exists?(user_id: viewer.id)

  # "Rita, Tiago and 1 more": who is in a team one may ask to join, by first name.
  def team_first_names(places)
    named, hidden = places.map(&:user).partition { |user| user.visibility == "public" }
    names = named.map { |user| user.display_name.split.first }.join(", ")
    return names if hidden.empty?

    names.empty? ? t("teams.players", count: hidden.size) : t("teams.and_more", names: names, count: hidden.size)
  end

  # A button that accepts or ends a place. It says what the place was when drawn, so an old page changes nothing, and
  # whom or which team it is about to who hears the page.
  def team_place_button(place, text, method, about = nil, data: {})
    label = "#{text}: #{about}" if about
    button_to text, team_membership_path(place, locale: params[:locale]),
              method: method, params: { was: place.status }, form: { data: data }, "aria-label": label,
              data: { ask_yes: text },
              class: small_button_classes(method == :patch ? :primary : :secondary)
  end

  def team_leave_question(team)
    heir = team.successor if team.owned_by?(current_user)
    return t("teams.leave_captain_confirm", name: team.name, player: heir.display_name) if heir

    t(team.owned_by?(current_user) ? "teams.leave_last_confirm" : "teams.leave_confirm", name: team.name)
  end
end
