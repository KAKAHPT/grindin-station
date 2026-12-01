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

  private

  def organizer_count(kind)
    case kind
    when :tournaments then Tournament.staffed_by(current_user).where.not(state: :canceled).count
    when :leagues then League.staffed_by(current_user).where.not(state: :canceled).count
    when :circuits then Circuit.for_organizer(current_user.event_organizer).count
    end
  end
end
