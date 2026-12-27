# frozen_string_literal: true

module OrganizersHelper
  # "15 events · 1 circuit · 1 follower": the organizer page's figures in words, without the zeros; nil when all are.
  def organizer_facts(events:, circuits:, followers:)
    facts = { events: ["organizers.events_count", events], circuits: ["lists.circuits_count", circuits],
              followers: ["follows.followers_count", followers] }
    words = facts.filter_map { |key, (text, count)| organizer_fact(key, t(text, count: count)) if count.positive? }
    safe_join(words, " · ") if words.any?
  end

  # Their tickets on the Road to Euro: "13 Euro tickets · 4 given · 2 still to give", without the zeros.
  def organizer_euro_facts(figures)
    given, to_give = figures.values_at(:given, :to_give)
    safe_join([number_in_bold(t("road.event.tickets", count: figures[:tickets])),
               (t("road.organizer.given", count: given) if given.positive?),
               (t("road.page.to_give", count: to_give) if to_give.positive?)].compact, " · ")
  end

  private

  def organizer_fact(key, words) = tag.span(number_in_bold(words), data: { stat: key })

  def number_in_bold(words)
    before, number, after = words.partition(/\d+/)
    safe_join([before, tag.b(number), after])
  end
end
