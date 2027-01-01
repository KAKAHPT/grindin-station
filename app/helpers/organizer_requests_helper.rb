# frozen_string_literal: true

module OrganizerRequestsHelper
  # The choices of one question of the request to organize, in the page's language.
  def organizer_request_options(scope, values)
    values.map { |value| [t("organizer_requests.answers.#{scope}.#{value}"), value] }
  end

  # The Home's button: to Organizer mode for whoever organizes, to the request for everybody else. The links to the
  # request are not fetched ahead: signed out, it keeps itself as the page to come back to after signing in.
  def home_organize_link
    organizer = current_user&.organizer?
    link_to organizer ? organizer_root_path(locale: params[:locale]) : organizer_request_path(locale: params[:locale]),
            class: "hc-btn hc-btn-lg hc-btn-cut", data: { home_organize: true, turbo_prefetch: false } do
      tag.span(t(organizer ? "landing.home.organizer_area" : "landing.home.organize"))
    end
  end
end
