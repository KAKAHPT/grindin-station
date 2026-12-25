# frozen_string_literal: true

# The Metagame tab of a finished tournament (owner, 2026-12-10): the champion and the rest of the cut, the commanders
# played and the cards the frozen decklists run. Computed on request; the card count is cached per event.
# Spec docs/superpowers/specs/2026-12-10-metagame-design.md
class Metagame
  TOP_WITHOUT_CUT = 8
  CUT_ROUNDS = %w[SingleEliminationRound LeagueCutRound].freeze

  Commander = Data.define(:name, :names, :players, :share, :wins, :losses, :draws, :cut)
  Card = Data.define(:name, :scryfall_id, :decks, :share)

  attr_reader :event

  def initialize(event)
    @event = event
  end

  # Everyone who played, in final standings order.
  def players
    @players ||= Feeds::Standings.ranked(event, EventParticipant.standings_for(event, avatars: true))
  end

  def top
    @top ||= cut_ids.any? ? players.select { |entry| made_cut?(entry) } : players.first(TOP_WITHOUT_CUT)
  end

  def champion = top.first

  # The final's other players, in final standings order; none without a cut, or when it ended before its final.
  def finalists = @finalists ||= top.drop(1).select { |entry| final_ids.include?(entry.id) }

  def rest = top.drop(1) - finalists

  def made_cut?(entry) = cut_ids.include?(entry.id)

  # [won, lost, drawn], the cut's games included (its results are Advance, Eliminated and Penalty, which the standings'
  # own record leaves out). A walkover, or missing the cut, is no game.
  def record(entry)
    lost = cut_games(entry, Eliminated) + cut_games(entry, Penalty)
    [entry.number_of_wins + cut_games(entry, Advance), entry.number_of_losses + lost, entry.number_of_draws]
  end

  def commanders
    @commanders ||=
      players.select { |entry| entry.commander_text.present? }
        .group_by { |entry| commander_names(entry) }
        .map { |names, entries| commander_row(names, entries) }
        .sort_by { |row| [-row.players, row.name] }
  end

  # How many players' frozen decklists hold cards.
  def decklists = card_counts[:decklists]

  def cards = card_counts[:cards]

  private

  def cut_ids
    @cut_ids ||=
      begin
        cut = { rounds: { type: CUT_ROUNDS } }
        seated = Seating.joins(pod: :round).where(cut).select(:event_participant_id)
        advanced = Advance.current.joins(:round).where(cut).select(:event_participant_id)
        entries = event.event_participants
        entries.where(id: seated).or(entries.where(id: advanced)).pluck(:id).to_set
      end
  end

  def cut_games(entry, type)
    entry.results.count { |result| result.is_a?(type) && cut_seats.include?([entry.id, result.round_id]) }
  end

  # [participant, round] of every seat at a cut table.
  def cut_seats
    @cut_seats ||= Seating.joins(pod: :round).where(rounds: { event_id: event.id, type: CUT_ROUNDS })
      .pluck(:event_participant_id, "rounds.id").to_set
  end

  def final_ids
    @final_ids ||=
      begin
        final = event.rounds.where(type: CUT_ROUNDS).order(:number).last
        played = final&.last_single_elimination_round?
        played ? Seating.joins(:pod).where(pods: { round_id: final.id }).pluck(:event_participant_id).to_set : Set.new
      end
  end

  def commander_names(entry) = entry.commander_text.split(%r{\s+/\s+}).map(&:squish).sort

  def commander_row(names, entries)
    wins, losses, draws = entries.map { |entry| record(entry) }.transpose.map(&:sum)
    Commander.new(name: names.join(" / "), names: names, players: entries.size, share: entries.size.fdiv(players.size),
                  wins: wins, losses: losses, draws: draws, cut: entries.count { |entry| made_cut?(entry) })
  end

  # Every list counts, private ones too: only the share is shown, never whose list it is (owner, 2026-12-10).
  def card_counts
    @card_counts ||=
      begin
        ids = players.map(&:id)
        scope = EventParticipant.where(id: ids)
        key = ["metagame-cards", event.id, ids.size, scope.maximum(:updated_at)&.to_i]
        Rails.cache.fetch(key, expires_in: 1.day) { count_cards(scope.pluck(:deck_snapshot)) }
      end
  end

  def count_cards(snapshots)
    lists = card_lists(snapshots)
    copies = lists.flatten.group_by { |row| row["name"] }
    cards = copies.map { |name, rows| card(name, rows, lists.size) }
    { decklists: lists.size, cards: cards.sort_by { |card| [-card.decks, card.name] } }
  end

  # Each list's cards, one row per name.
  def card_lists(snapshots)
    snapshots.filter_map { |snapshot| Array(snapshot&.dig("cards")).uniq { |row| row["name"] }.presence }
  end

  def card(name, copies, lists)
    Card.new(name: name, scryfall_id: copies.filter_map { |row| row["scryfall_id"] }.first,
             decks: copies.size, share: copies.size.fdiv(lists))
  end
end
