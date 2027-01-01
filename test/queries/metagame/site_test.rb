# frozen_string_literal: true

require "test_helper"

# The site's Metagame page (2026-12-11): every finished cEDH tournament feeds one page of commanders,
# winners and cards.
class MetagameSiteTest < ActiveSupport::TestCase # rubocop:disable Metrics/ClassLength
  include MetagameWorld

  Site = Metagame::Site

  KRAUM = "Kraum, Ludevic's Opus / Tymna the Weaver"
  KINNAN = "Kinnan, Bonder Prodigy"
  TIVIT = "Tivit, Seller of Secrets"

  setup do
    travel_to Time.zone.local(2026, 12, 11, 12)
    clear_finished_tournaments
    @lisbon = finished_tournament(at: Time.zone.local(2026, 11, 20), country: "PT", name: "Lisbon Cup",
                                  commanders: [KRAUM, KRAUM, KINNAN, TIVIT, nil, nil, nil, nil])
    @madrid = finished_tournament(at: Time.zone.local(2026, 3, 1), country: "ES", name: "Madrid Clash",
                                  commanders: [KINNAN, "Tymna the Weaver / Kraum, Ludevic's Opus"] + ([nil] * 6))
    @older = finished_tournament(at: Time.zone.local(2025, 6, 1), country: "PT", name: "Porto 2025",
                                 commanders: [KINNAN, KINNAN, KINNAN, TIVIT, nil, nil, nil, nil])
  end

  test "all time: commanders from every finished tournament, partners in either order one row, most played first" do
    site = Site.new(period: "all")

    assert_equal [KINNAN, KRAUM, TIVIT], site.commanders.map(&:name)
    assert_equal [5, 3, 2], site.commanders.map(&:decks)
    assert_in_delta 0.5, site.commanders.first.share
    assert_equal({ events: 3, decks: 10, commanders: 3, decklists: 0 }, site.figures)
  end

  test "a bracket or casual tournament stays out until an admin says its format counts" do
    @madrid.update!(game_format: "bracket_4")
    assert_equal 2, Site.new(period: "all").figures[:events]

    FormatCounts.set!(:metagame, "bracket_4", true)
    assert_equal 3, Site.new(period: "all").figures[:events]
    @madrid.update!(game_format: "bracket_3")
    assert_equal 2, Site.new(period: "all").figures[:events]
  end

  test "an event on the last evening of its year, in its own place, is of that year" do
    @older.update!(time_zone: "America/Sao_Paulo", start_time: "2025-12-31T22:00", end_time: "2026-01-01T06:00")

    assert_equal 1, Site.new(period: "2025").figures[:events]
    assert_equal 2, Site.new(period: "2026").figures[:events]
  end

  test "a commander's wins, losses and top cuts add up across tournaments" do
    kinnan = Site.new(period: "all").commanders.first
    entries = EventParticipant.where(commander: KINNAN).includes(:results).to_a

    assert_equal entries.sum(&:number_of_wins), kinnan.wins
    assert_equal entries.sum(&:number_of_losses), kinnan.losses
    assert_equal 0, kinnan.cut, "none of these tournaments had a cut"
  end

  test "the page opens on the year of the latest tournament" do
    site = Site.new({})

    assert_equal "2026", site.period
    assert_equal %w[2026 2025], site.years
    assert_equal [KRAUM, KINNAN, TIVIT], site.commanders.map(&:name)
    assert_predicate site, :opening_period?
    assert_not_predicate Site.new(period: "2025"), :opening_period?
  end

  test "the last three months" do
    assert_equal [@lisbon.id], Site.new(period: "3m").events.map(&:id)
  end

  test "country and size narrow the tournaments; unknown values are ignored" do
    assert_equal [@lisbon.id, @older.id], Site.new(period: "all", country: "PT").events.map(&:id)
    assert_empty Site.new(period: "all", size: "20").events
    assert_equal 3, Site.new(period: "all", country: "<x>", size: "7", extra: "1").events.size
    assert_equal "2026", Site.new(period: "1999").period
    assert_equal %w[ES PT], Site.new(period: "all").countries
  end

  test "only finished, visible cEDH tournaments count" do
    running = finished_tournament(at: Time.zone.local(2026, 12, 1), country: "PT", name: "Running",
                                  commanders: [TIVIT] * 8, state: :swiss)
    canceled = finished_tournament(at: Time.zone.local(2026, 12, 2), country: "PT", name: "Canceled",
                                   commanders: [TIVIT] * 8, state: :canceled)

    ids = Site.new(period: "all").events.map(&:id)

    assert_not_includes ids, running.id
    assert_not_includes ids, canceled.id
  end

  test "winners: every tournament whose winner registered a commander, the newest first; champions the first six" do
    finished_tournament(at: Time.zone.local(2026, 5, 1), country: "PT", name: "Nobody said", commanders: [nil] * 8)
    site = Site.new(period: "all")

    assert_equal(["Lisbon Cup", "Madrid Clash", "Porto 2025"], site.winners.map { |row| row.event.name })
    assert_equal [KRAUM, KINNAN, KINNAN], site.winners.map(&:commander)
    assert_equal Metagame.new(@lisbon).champion.id, site.winners.first.entry.id
    assert_equal 8, site.winners.first.players
    assert_equal site.winners.map(&:event), site.champions.map(&:event)

    7.times do |i|
      finished_tournament(at: Time.zone.local(2026, 6, i + 1), country: "PT", name: "Cup #{i}", commanders: [TIVIT] * 8)
    end
    assert_equal [10, 6], [Site.new(period: "all").winners.size, Site.new(period: "all").champions.size]
  end

  test "cards: the share of every frozen list of the selection" do
    first, second = @lisbon.event_participants.order(:created_at).first(2)
    first.update_columns(deck_snapshot: snapshot("Dark Ritual", "Sol Ring")) # rubocop:disable Rails/SkipsModelValidations
    second.update_columns(deck_snapshot: snapshot("Sol Ring")) # rubocop:disable Rails/SkipsModelValidations
    @madrid.event_participants.first.update_columns(deck_snapshot: snapshot("Sol Ring", "Mana Crypt")) # rubocop:disable Rails/SkipsModelValidations

    site = Site.new(period: "all")

    assert_equal 3, site.decklists
    assert_equal([["Sol Ring", 3], ["Dark Ritual", 1], ["Mana Crypt", 1]], site.cards.map { |c| [c.name, c.decks] })
    assert_in_delta 1.0, site.cards.first.share
    assert_equal "id-sol-ring", site.cards.first.scryfall_id
  end

  test "no finished tournament: an empty page, nothing raised" do
    Event.where(id: [@lisbon, @madrid, @older].map(&:id)).update_all(state: Tournament.states[:swiss]) # rubocop:disable Rails/SkipsModelValidations
    site = Site.new({})

    assert_empty site.commanders
    assert_empty site.winners
    assert_empty site.cards
    assert_equal({ events: 0, decks: 0, commanders: 0, decklists: 0 }, site.figures)
    assert_equal "all", site.period
  end

  test "a tournament an admin left out of the metagame counts nowhere, not on its circuit's tab either" do
    circuit = circuits(:standard_circuit)
    @lisbon.update_columns(metagame_excluded: true, circuit_id: circuit.id) # rubocop:disable Rails/SkipsModelValidations

    site = Site.new(period: "all")

    assert_not_includes site.events.map(&:id), @lisbon.id
    assert_equal [KINNAN, KRAUM, TIVIT], site.commanders.map(&:name)
    assert_equal [4, 1, 1], site.commanders.map(&:decks)
    assert_empty Site.new({}, circuit).events
  end

  test "for a circuit: only its tournaments, opening on all time" do
    circuit = circuits(:standard_circuit)
    @older.update_columns(circuit_id: circuit.id) # rubocop:disable Rails/SkipsModelValidations

    site = Metagame::Site.new({}, circuit)

    assert_equal "all", site.period
    assert_equal [@older], site.events
    assert_equal ["2025"], site.years
    assert_equal ["PT"], site.countries
    assert_equal [KINNAN, TIVIT], site.commanders.map(&:name)
  end

  test "for an organizer: only their tournaments, organized together and off the site included, on the latest year" do
    mine = event_organizers(:standard_organizer)
    other = EventOrganizer.create!(user: users(:player_one), name: "Another")
    @madrid.update_columns(event_organizer_id: other.id) # rubocop:disable Rails/SkipsModelValidations
    @lisbon.update_columns(hidden_by_admin: true, unlisted: true) # rubocop:disable Rails/SkipsModelValidations

    site = Site.new({}, organizer: mine)
    assert_equal ["2026", %w[2026 2025], [@lisbon]], [site.period, site.years, site.events]
    assert_equal [@lisbon, @older], Site.new({ period: "all" }, organizer: mine).events
    assert_equal [@madrid], Site.new({}, organizer: other).events
    assert_equal [@madrid, @older], Site.new(period: "all").events, "off the site, it stays out of everybody's page"

    EventCollaboration.create!(event: @madrid, event_organizer: mine, state: "accepted")
    assert_equal [@lisbon, @madrid], Site.new({}, organizer: mine).events
  end

  test "for an organizer: what an admin left out and formats that do not count stay out" do
    mine = event_organizers(:standard_organizer)
    @lisbon.update_columns(metagame_excluded: true) # rubocop:disable Rails/SkipsModelValidations
    @madrid.update_columns(game_format: "casual") # rubocop:disable Rails/SkipsModelValidations

    assert_equal [@older], Site.new({ period: "all" }, organizer: mine).events
  end

  private

  def snapshot(*names)
    { "name" => "Deck", "cards" => names.map { |name| { "name" => name, "scryfall_id" => "id-#{name.parameterize}" } } }
  end
end
