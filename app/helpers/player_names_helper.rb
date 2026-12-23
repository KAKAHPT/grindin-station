# frozen_string_literal: true

# The Player names select of a tournament's Settings and a league's form (PlayerNames).
module PlayerNamesHelper
  def player_names_options = PlayerNames::MODES.map { |mode| [t("player_names.options.#{mode}"), mode] }

  # A participant's name for a narrow cell: as `truncate(name)` always was, but a shown Discord username is never cut
  # (it is how players find each other); with Name / Discord only the account's name is shortened before it.
  def short_player_name(participant)
    handle = participant.respond_to?(:real_name) && PlayerNames.shown_handle(participant)
    return truncate(participant.name) unless handle
    return handle if participant.name == handle

    "#{truncate(participant.real_name, length: 18)} / #{handle}"
  end

  # What a name's title says: the whole name where the page cuts it (over: the letters that fit), nothing where it is
  # already read whole (owner, 2026-12-23: a bubble repeating the name under the mouse).
  def cut_name_title(name, over: 30) = (name if name.to_s.length > over)

  # The name as the event's lists draw it (standings, pairings, league tables). With Name / Discord the two parts
  # are separate spans: from 640 px one line "Name / username", on a phone the username on its own smaller line
  # under the name (owner, 2026-12-22), so it is always read whole. cut: the name's old 30-letter cut.
  def player_name_html(participant, cut: false)
    handle = participant.respond_to?(:real_name) && PlayerNames.shown_handle(participant)
    return (cut ? truncate(participant.name) : participant.name) if !handle || participant.name == handle

    name_and_handle(cut ? truncate(participant.real_name) : participant.real_name, handle)
  end

  private

  def name_and_handle(real, handle)
    tag.span(class: "pn") do
      safe_join([tag.span(real, class: "pn-real", data: { name_real: true }),
                 tag.span(" / ", class: "pn-sep", aria: { hidden: true }),
                 tag.span(handle, class: "pn-handle", data: { name_handle: true })])
    end
  end
end
