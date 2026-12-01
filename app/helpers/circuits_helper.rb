# frozen_string_literal: true

# The circuit pages: its points rules in plain words (so a player can recompute the standings), shared places and
# events played / counted.
module CircuitsHelper
  # One line per tier (or "Every event" for a fixed table), then one line with participation, best X and the split.
  def circuit_rules_lines(rules)
    tiers = rules.tiers.each_with_index.map { |tier, index| circuit_tier_line(rules, tier, rules.tiers[index + 1]) }
    tiers + [circuit_rules_extras(rules)]
  end

  # 1, 2, 2, 4: a place is shared when points, best result and events counted are all equal.
  def circuit_places(standings)
    keys = standings.map { |row| [row.points, row.best_result, row.events_counted] }
    keys.map { |key| keys.index(key) + 1 }
  end

  def circuit_events(standing)
    counted = standing.events_counted
    return standing.events_count.to_s if counted.zero? || counted >= standing.events_count

    t("lists.circuits.rules.events_counted", played: standing.events_count, counted: standing.events_counted)
  end

  private

  def circuit_tier_line(rules, tier, following)
    points = t("lists.circuits.rules.points", first: tier[:first], second: tier[:second_to_fourth],
                                              rest: tier[:rest_of_cut])
    "#{circuit_tier_label(rules, tier, following)}: #{points}"
  end

  def circuit_tier_label(rules, tier, following)
    return t("lists.circuits.rules.every_event") if rules.mode == "fixed" || rules.tiers.one?

    name = tier[:name].presence || t("lists.circuits.rules.tier")
    from = tier[:min_players]
    to = following && (following[:min_players] - 1)
    t("lists.circuits.rules.#{circuit_tier_range(from, to)}", name: name, from: from, to: to)
  end

  # "up to 24", "25 to 39", "40 or more".
  def circuit_tier_range(from, to)
    return "up_to" if from == 1

    to ? "range" : "or_more"
  end

  def circuit_rules_extras(rules)
    parts = [t("lists.circuits.rules.participation", count: rules.participation)]
    best = rules.best_results
    parts << (best ? t("lists.circuits.rules.best", count: best) : t("lists.circuits.rules.all"))
    parts << t("lists.circuits.rules.split") if rules.split_final?
    parts.join(" · ")
  end

  # The event form's Circuit field: the organizer's own circuits, then other organizers' circuits open to requests
  # (choosing one sends a request, Circuits::Join), the event's current circuit always among them.
  def circuit_choice_options(event)
    organizer = event.event_organizer || current_user.event_organizer
    mine = organizer ? organizer.circuits.order(:name).to_a : []
    groups = [[t("organizer.circuit_requests.mine"), mine.pluck(:name, :id)]]
    others = open_circuit_options(event, organizer, mine)
    groups << [t("organizer.circuit_requests.open"), others] if others.any?
    grouped_options_for_select(groups, event.circuit_id)
  end

  def open_circuit_options(event, organizer, mine)
    others = Circuit.where(accepts_requests: true).where.not(event_organizer: organizer)
      .preload(event_organizer: :user).order(:name).to_a
    current = event.circuit
    others << current if current && mine.exclude?(current) && others.exclude?(current)
    others.map { |circuit| ["#{circuit.name} · #{circuit.event_organizer.name}", circuit.id] }
  end
end
