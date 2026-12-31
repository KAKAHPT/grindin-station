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

  # "Second warning for slow play.": the next one counted (Infractions::Repeats). When an earlier one was not a Warning
  # it is the second time, not the second Warning.
  def repeat_count_words(repeat)
    number = repeat.next_number
    key = number <= 5 ? "n#{number}" : "more"
    t("organizer.infractions.repeat.#{repeat_noun(repeat)}.#{key}", count: number,
                                                                    category: repeat_category(repeat.category))
  end

  # "The first was in round 1, given by Ana.", with only what is known of it.
  def repeat_first_words(repeat)
    place = repeat_place(repeat.first.pod&.round)
    judge = repeat.first.given_by
    known = { place: place, judge: (judge.name if judge && !judge.anonymized?) }.compact
    t("organizer.infractions.repeat.#{repeat_noun(repeat)}.first_#{known.keys.join('_')}", **known) if known.any?
  end

  private

  def repeat_noun(repeat) = repeat.only_warnings ? "warning" : "time"

  # "slow play", inside a sentence; Minor and Major say nothing without their kind.
  def repeat_category(category)
    return t("organizer.infractions.repeat.#{category}") if category.in?(%w[minor major])

    infraction_word(:categories, category).sub(/\A./, &:downcase)
  end

  def repeat_place(round)
    case round
    when nil then nil
    when LeagueGameRound then t("organizer.infractions.repeat.in_game", number: round.number)
    when SingleEliminationRound then t("organizer.infractions.repeat.in_cut", name: round.display_name)
    else t("organizer.infractions.repeat.in_round", number: round.number)
    end
  end
end
