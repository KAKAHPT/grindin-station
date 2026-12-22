# frozen_string_literal: true

module InfractionsHelper
  # A kind, category or penalty in the reader's language: infraction_word(:penalties, "game_loss").
  def infraction_word(group, key) = t("organizer.infractions.#{group}.#{key}")

  # [["Warning", "warning"], ...] for a select.
  def infraction_options(group, keys) = keys.map { |key| [infraction_word(group, key), key] }

  def infraction_categories_grouped_by_kind
    Infraction.kinds.to_h do |kind, code|
      [infraction_word(:kinds, kind),
       infraction_options(:categories, Infraction.categories.select { |_, v| v / 100 * 100 == code }.keys)]
    end
  end

  # What the infraction is about: its table and round, or the event alone.
  def infraction_context(infraction)
    pod = infraction.pod
    event = infraction.event
    return t("organizer.infractions.about_event", event: event.name) if pod.nil?

    t("organizer.infractions.about_table", table: pod.number, round: pod.round.display_name, event: event.name)
  end
end
