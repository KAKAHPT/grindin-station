# frozen_string_literal: true

# A team's people on the account's Team page, and the pieces of the team's public page (teams/show).
module TeamsHelper
  # The next events and the results in sight; the rest is behind Show all.
  ROWS_SHOWN = 5

  # "Team · Lisboa", under the name.
  def team_line(team) = [t("teams.page.label"), team.location].compact.join(" · ")

  # [[key, value, label]], only what there is. Without the rankings the conversion stands in the Elo's place.
  def team_figures(figures)
    last = figures.average_elo ? :average_elo : :conversion
    [[:tournaments, figures.tournaments, t("profiles.nouns.tournament", count: figures.tournaments)],
     [:win_rate, figures.win_rate && percent(figures.win_rate), t("profiles.games_won")],
     [last, team_last_figure(figures), t(last == :conversion ? "profiles.conversion" : "teams.page.average_elo")]]
      .select(&:second)
  end

  # A player's picture, the initial without one, nothing at all about a hidden profile (nil). name: for who hears the
  # page, where the name is not written beside it.
  def team_face(user, variant: :thumb, name: false)
    said = name ? { role: "img", "aria-label": user.display_name } : { "aria-hidden": true }
    return tag.span((user.display_name.first.upcase if user), class: "te-face", **said) unless user&.avatar&.attached?

    image_tag url_for(user.avatar.variant(variant)), alt: (name ? user.display_name : ""), class: "te-face"
  end

  # "13 Dec"; with the year once it is almost one ago.
  def team_result_day(event)
    l(event.start_time, format: event.start_time > 11.months.ago ? "%-d %b" : "%-d %b %Y")
  end

  # The line under a member's name: Captain, then the country.
  def team_member_line(team, user)
    country = country_name(user.country) if user.country.present?
    [(t("teams.captain") if team.owned_by?(user)), country].compact.join(" · ")
  end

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

  private

  def team_last_figure(figures) = figures.average_elo || (percent(figures.conversion) if figures.conversion)
end
