# frozen_string_literal: true

# The circuit pages: its points rules as tier cards (so a player can recompute the standings), shared places and
# events played / counted.
module CircuitsHelper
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

  TIER_TONES = %w[bronze silver gold platinum].freeze
  CHART_PLACES = %i[first second_to_fourth rest_of_cut].freeze

  # The organizer's Points chart, one card per tier (lowest first): its name, the field it covers and three steps
  # (1st, 2nd–4th, rest of the cut) whose heights follow the square root of the points, so small values still show.
  def circuit_tier_cards(rules)
    top = rules.tiers.flat_map { |tier| CHART_PLACES.map { |place| tier[place].to_i } }.max.to_i
    rules.tiers.each_with_index.map { |tier, index| circuit_tier_card(rules, tier, index, top) }
  end

  # The tier an event of the circuit falls in at this moment, from its registered players: { name:, tone: }, or nil
  # when the circuit gives the same points to every event (fixed table or a single tier).
  def circuit_event_tier(rules, players)
    return if rules.mode == "fixed" || rules.tiers.size < 2

    tier = rules.tier_for(players.to_i)
    index = rules.tiers.index(tier)
    { name: circuit_tier_name(rules, tier), tone: TIER_TONES.fetch(index, "platinum") }
  end

  # Participation, best results and the split, each a short pill under the chart.
  def circuit_rules_pills(rules)
    best = rules.best_results
    [t("lists.circuits.rules.participation", count: rules.participation),
     best ? t("lists.circuits.rules.best", count: best) : t("lists.circuits.rules.all"),
     (t("lists.circuits.rules.split") if rules.split_final?)].compact
  end

  private

  def circuit_tier_card(rules, tier, index, top)
    { name: circuit_tier_name(rules, tier), range: circuit_tier_players(rules, tier, rules.tiers[index + 1]),
      tone: rules.tiers.one? ? "silver" : TIER_TONES.fetch(index, "platinum"),
      steps: CHART_PLACES.map { |place| circuit_step(place, tier[place].to_i, top) } }
  end

  def circuit_tier_name(rules, tier)
    return t("lists.circuits.rules.every_event") if rules.mode == "fixed" || rules.tiers.one?

    tier[:name].presence || t("lists.circuits.rules.tier")
  end

  def circuit_tier_players(rules, tier, following)
    return t("lists.circuits.rules.any_size") if rules.mode == "fixed" || rules.tiers.one?

    from = tier[:min_players]
    to = following && (following[:min_players] - 1)
    t("lists.circuits.rules.players_#{circuit_tier_range(from, to)}", from: from, to: to)
  end

  def circuit_step(place, points, top)
    height = top.positive? ? (Math.sqrt(points.to_f / top) * 100).round : 0
    { label: t("organizer.circuits.points.#{place}"), points: points, height: points.positive? ? [height, 12].max : 4 }
  end

  # "up to 24", "25 to 39", "40 or more".
  def circuit_tier_range(from, to)
    return "up_to" if from == 1

    to ? "range" : "or_more"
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
