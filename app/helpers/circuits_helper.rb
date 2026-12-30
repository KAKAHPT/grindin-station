# frozen_string_literal: true

# The circuit pages: its points rules as tier cards (so a player can recompute the standings) and events
# played / counted.
module CircuitsHelper
  # Why the Final section has no Invite N (review, 2026-12-17) and where to go: a draft final to open its
  # registration, a canceled one to choose another final, any other to add the next players on its Players tab.
  def circuit_final_closed(circuit, final)
    case final.state
    when "draft" then ["draft", organizer_tournament_path(final)]
    when "canceled" then ["canceled", edit_organizer_circuit_path(circuit)]
    else ["closed", organizer_tournament_event_participants_path(final, layout: "application")]
    end
  end

  # The circuit form's final choices (Circuit.final_choices): "name · day", the day left out when to be announced.
  def circuit_final_options(circuit)
    Circuit.final_choices(circuit.event_organizer || current_user.event_organizer, circuit).map do |event|
      day = l(event.start_time.to_date, format: :short) if event.start_time && !event.date_tba
      [[event.name, day].compact.join(" · "), event.id]
    end
  end

  # A circuit card's next event (2026-12-17): the town of its address, else its name, and the day:
  # "Braga · 10 Jan".
  def circuit_card_next(event)
    place = event.address.to_s.split(",").last.to_s.strip.presence || event.name
    "#{place} · #{l(event.start_time.to_date, format: '%-d %b')}"
  end

  # The final on a card: its town (or name) and day; a final whose date is to be announced shows no day.
  def circuit_card_final(event)
    place = event.address.to_s.split(",").last.to_s.strip.presence || event.name
    return place if event.date_tba || event.start_time.nil?

    "#{place} · #{l(event.start_time.to_date, format: '%-d %b')}"
  end

  def circuit_events(standing)
    counted = standing.events_counted
    return standing.events_count.to_s if counted.zero? || counted >= standing.events_count

    t("lists.circuits.rules.events_counted", played: standing.events_count, counted: standing.events_counted)
  end

  TIER_TONES = %w[bronze silver gold platinum diamond].freeze
  CHART_PLACES = %i[first second_to_fourth rest_of_cut].freeze

  # The points rules, a column per tier (lowest first): its name, tone, the field it covers (nil when every event gives
  # the same) and the points of each place.
  def circuit_tiers(rules)
    rules.tiers.each_with_index.map do |tier, index|
      { name: circuit_tier_name(rules, tier), size: circuit_tier_size(rules, tier, rules.tiers[index + 1]),
        tone: rules.tiers.one? ? "silver" : TIER_TONES.fetch(index, "diamond"),
        **CHART_PLACES.index_with { |place| tier[place].to_i } }
    end
  end

  # "13 events · 38 players · season 2027", what is zero left out; nil when all are (the organizer page's line).
  def circuit_words(events:, players:, season:)
    words = [(number_in_bold(t("lists.events_count", count: events)) if events.positive?),
             (number_in_bold(t("rankings.count_players", count: players)) if players.positive?),
             (t("lists.circuits.season_year", year: season) if season)].compact
    safe_join(words, " · ") if words.any?
  end

  # The tier an event of the circuit falls in at this moment, from its registered players: { name:, tone: }, or nil
  # when the circuit gives the same points to every event (fixed table or a single tier).
  def circuit_event_tier(rules, players)
    return if rules.mode == "fixed" || rules.tiers.size < 2

    tier = rules.tier_for(players.to_i)
    index = rules.tiers.index(tier)
    { name: circuit_tier_name(rules, tier), tone: TIER_TONES.fetch(index, "diamond") }
  end

  # Participation, best results and the split, each a short pill under the cards.
  def circuit_rules_pills(rules)
    best = rules.best_results
    [t("lists.circuits.rules.participation", count: rules.participation),
     best ? t("lists.circuits.rules.best", count: best) : t("lists.circuits.rules.all"),
     (t("lists.circuits.rules.split") if rules.split_final?)].compact
  end

  # "43/48" for the next event on a phone, "43" without a limit.
  def circuit_event_count(event, enrolled)
    limit = event.maximum_participants
    limit.finite? && limit.positive? ? "#{enrolled}/#{limit}" : enrolled.to_s
  end

  private

  def circuit_tier_name(rules, tier)
    return t("lists.circuits.rules.every_event") if rules.mode == "fixed" || rules.tiers.one?

    tier[:name].presence || t("lists.circuits.rules.tier")
  end

  # "up to 24", "25 to 39", "40 or more"; nothing when every event gives the same points.
  def circuit_tier_size(rules, tier, following)
    return if rules.mode == "fixed" || rules.tiers.one?

    from = tier[:min_players]
    to = following && (following[:min_players] - 1)
    t("lists.circuits.rules.size_#{circuit_tier_range(from, to)}", from: from, to: to)
  end

  def circuit_tier_range(from, to)
    return "up_to" if from == 1

    to ? "range" : "or_more"
  end

  # The event form's Circuit field: the organizer's own circuits, then other organizers' circuits open to requests
  # (choosing one sends a request, Circuits::Join), the event's current circuit, or the one asked for,
  # always among them.
  def circuit_choice_options(event)
    organizer = event.event_organizer || current_user.event_organizer
    mine = organizer ? organizer.circuits.order(:name).to_a : []
    groups = [[circuit_group_title(organizer), mine.pluck(:name, :id)]]
    others = open_circuit_options(event, organizer, mine)
    groups << [t("organizer.circuit_requests.open"), others] if others.any?
    grouped_options_for_select(groups, chosen_circuit(event)&.id)
  end

  # The circuit asked for while its answer is awaited, else the event's: with the field blank, saving any other setting
  # withdrew the request (seen on staging, 2026-12-28).
  def chosen_circuit(event)
    (event.circuit_requests.pending.first&.circuit if event.persisted?) || event.circuit
  end

  # A Staff organizer editing someone else's event picks among its owner's circuits, not their own.
  def circuit_group_title(organizer)
    return t("organizer.circuit_requests.mine") if organizer.nil? || organizer.user_id == current_user.id

    t("organizer.circuit_requests.of", name: organizer.name)
  end

  def open_circuit_options(event, organizer, mine)
    others = Circuit.shown.where(accepts_requests: true).where.not(event_organizer: organizer)
      .preload(event_organizer: :user).order(:name).to_a
    current = chosen_circuit(event)
    others << current if current && mine.exclude?(current) && others.exclude?(current)
    others.map { |circuit| ["#{circuit.name} · #{circuit.event_organizer.name}", circuit.id] }
  end
end
