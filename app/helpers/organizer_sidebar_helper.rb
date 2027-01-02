# frozen_string_literal: true

# Organizer mode's left menu and the dashboard pills: what the viewer organizes or works, per kind.
module OrganizerSidebarHelper
  # Each kind: the list it opens, its icon, and its create page (organizers only).
  ORGANIZER_KINDS = {
    tournaments: { icon: "trophy", list: :organizer_tournaments_path, new: :new_organizer_tournament_path },
    leagues: { icon: "calendar-dots", list: :organizer_leagues_path, new: :new_organizer_league_path,
               feature: :leagues },
    circuits: { icon: "tree-structure", list: :organizer_circuits_path, new: :new_organizer_circuit_path,
                feature: :circuits, organizers_only: true }
  }.freeze

  # The kinds this viewer gets, with their count: {tournaments: 4, leagues: 3, circuits: 1}. A paused module is
  # absent, and circuits too for staff who organize nothing (circuits belong to an organizer).
  def organizer_counts
    @organizer_counts ||=
      ORGANIZER_KINDS.each_with_object({}) do |(kind, spec), counts|
        next if spec[:feature] && !Features.on?(spec[:feature])
        next if spec[:organizers_only] && !current_user.organizer?

        counts[kind] = organizer_count(kind)
      end
  end

  def organizer_kind(kind) = ORGANIZER_KINDS.fetch(kind)

  # The organizer guide in each language it is written in (public/guides): the file and the name it is saved with. A
  # changed guide needs a new number: public/ is kept a year in the browser.
  ORGANIZER_GUIDES = {
    en: ["organizer-guide-en-4.pdf", "Grindin-Station-Organizer-Guide.pdf"],
    pt: ["organizer-guide-pt-4.pdf", "Grindin-Station-Guia-do-Organizador.pdf"]
  }.freeze

  # Downloads the guide in the reader's language, else in English. text: the link's own, where the guide is named beside
  # it; symbol, words: classes of the symbol and of the text.
  def organizer_guide_link(text: t("organizer.dashboard.guide"), symbol: nil, words: nil, **)
    file, name = ORGANIZER_GUIDES.fetch(I18n.locale, ORGANIZER_GUIDES[:en])
    link_to("/guides/#{file}", download: name, **) do
      safe_join([icon("download-simple", class: symbol), tag.span(text, class: words)])
    end
  end

  private

  def organizer_count(kind)
    case kind
    when :tournaments then Tournament.staffed_by(current_user).where.not(state: :canceled).count
    when :leagues then League.staffed_by(current_user).where.not(state: :canceled).count
    when :circuits then Circuit.for_organizer(current_user.event_organizer).count
    end
  end

  # The organizer profile's pages, for its lines in the menu and for the phones' button.
  def organizer_about_tabs
    Organizer::AboutController::SECTIONS.map do |section|
      { label: t("organizer.about.sections.#{section}"), active: section == about_section,
        path: edit_organizer_about_path(section: (section unless section == "profile")) }
    end
  end
end
