# frozen_string_literal: true

require "test_helper"

# The Metagame tab of a finished tournament (owner, 2026-12-10): the champion, the cut, the commanders and the most
# played cards, like TopDeck's.
class MetagameTest < ActiveSupport::TestCase
  KRAUM = "Kraum, Ludevic's Opus / Tymna the Weaver"
  KINNAN = "Kinnan, Bonder Prodigy"

  setup do
    @event = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer), state: :swiss)
    @event.update_columns(swiss_rounds_count: 1, top_cut_size: 4) # rubocop:disable Rails/SkipsModelValidations
    @event.rounds.create!(type: SwissRound, number: 1)
    TournamentBuilder.play_round!(@event, winners: { 1 => 0, 2 => 0 })
  end

  test "the champion leads, the final's other players follow, then the rest of the cut" do
    cut = @event.rounds.create!(type: SingleEliminationRound, number: 2)
    seated = Seating.where(pod: cut.pods).order(:order).map(&:event_participant)
    TournamentBuilder.play_round!(@event, winners: { 1 => 1 })
    seated.each_with_index { |entry, i| entry.update_columns(final_position: i == 1 ? 1 : i + 2) } # rubocop:disable Rails/SkipsModelValidations
    finish!

    meta = Metagame.new(@event)

    assert_equal seated[1], meta.champion
    assert_equal 4, meta.top.size
    assert_equal (seated - [seated[1]]).to_set, meta.finalists.to_set
    assert_empty meta.rest
    assert(meta.top.all? { |entry| meta.made_cut?(entry) })
    assert_equal 8, meta.players.size
  end

  # The cut writes Advance and Eliminated, which the standings' own record leaves out.
  test "the record counts the games of the cut, never a walkover nor missing the cut" do
    cut = @event.rounds.create!(type: SingleEliminationRound, number: 2)
    seated = Seating.where(pod: cut.pods).order(:order).map(&:event_participant)
    TournamentBuilder.play_round!(@event, winners: { 1 => 1 })
    cut.results.delete_all
    seated.each_with_index { |entry, i| (i == 1 ? Advance : Eliminated).create!(round: cut, event_participant: entry) }
    out = (@event.event_participants.to_a - seated).first
    Eliminated.create!(round: cut, event_participant: out)
    seated[1].update_columns(final_position: 1) # rubocop:disable Rails/SkipsModelValidations
    finish!

    meta = Metagame.new(@event)
    winner, loser, missed = [seated[1], seated[0], out].map { |entry| meta.players.find { |row| row.id == entry.id } }

    assert_equal winner.number_of_wins + 1, meta.record(winner).first
    assert_equal loser.number_of_losses + 1, meta.record(loser).second
    assert_equal missed.number_of_losses, meta.record(missed).second
  end

  test "commanders: partners in either order are one row, with players, share, W-L-D and the cut" do
    entries = @event.event_participants.order(:created_at).to_a
    entries[0].update_columns(commander: KRAUM) # rubocop:disable Rails/SkipsModelValidations
    entries[4].update_columns(commander: "Tymna the Weaver / Kraum, Ludevic's Opus") # rubocop:disable Rails/SkipsModelValidations
    entries[1].update_columns(commander: KINNAN) # rubocop:disable Rails/SkipsModelValidations
    finish!

    rows = Metagame.new(@event).commanders
    kraum = rows.first

    assert_equal [KRAUM, KINNAN], rows.map(&:name)
    assert_equal 2, kraum.players
    assert_in_delta 0.25, kraum.share
    assert_equal [entries[0], entries[4]].sum(&:number_of_wins), kraum.wins
    assert_equal [entries[0], entries[4]].sum(&:number_of_losses), kraum.losses
    assert_equal ["Kraum, Ludevic's Opus", "Tymna the Weaver"], kraum.names
  end

  test "cards: the share of the frozen lists that run each card, private lists counted too" do
    entries = @event.event_participants.order(:created_at).to_a
    entries[0].update_columns(deck_snapshot: snapshot("Dark Ritual", "Sol Ring")) # rubocop:disable Rails/SkipsModelValidations
    entries[1].update_columns(deck_snapshot: snapshot("Sol Ring")) # rubocop:disable Rails/SkipsModelValidations
    finish!

    meta = Metagame.new(@event)

    assert_equal 2, meta.decklists
    assert_equal([["Sol Ring", 2, 1.0], ["Dark Ritual", 1, 0.5]], meta.cards.map { |c| [c.name, c.decks, c.share] })
    assert_equal "id-sol-ring", meta.cards.first.scryfall_id
  end

  test "no cut: the first eight of the final standings, no finalists" do
    @event.update_columns(top_cut_size: 0) # rubocop:disable Rails/SkipsModelValidations
    finish!

    meta = Metagame.new(@event)

    assert_equal 8, meta.top.size
    assert_empty meta.finalists
    assert_not meta.made_cut?(meta.champion)
  end

  private

  def finish! = @event.update_column(:state, :finished) # rubocop:disable Rails/SkipsModelValidations

  def snapshot(*names)
    { "name" => "List", "commanders" => [], "cards" => names.map do |name|
      { "name" => name, "quantity" => 1, "group" => "Instant", "scryfall_id" => "id-#{name.parameterize}" }
    end }
  end
end
