# frozen_string_literal: true

require "test_helper"

# The site's Metagame page (2026-12-11): every finished cEDH tournament feeds one page of commanders,
# champions, colours and cards.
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
    assert_equal({ events: 3, decks: 10, commanders: 3, games: 6 }, site.figures)
    assert(site.commanders.all? { |row| row.move.nil? }, "all time has nothing before it to compare with")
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

  test "the page opens on the year of the latest tournament and compares it with the year before" do
    site = Site.new({})

    assert_equal "2026", site.period
    assert_equal %w[2026 2025], site.years
    assert_equal [KRAUM, KINNAN, TIVIT], site.commanders.map(&:name)
    kinnan = site.commanders.second
    assert_in_delta (2 / 6.0) - (3 / 4.0), kinnan.move
    assert_in_delta 0.5, site.commanders.first.move, 0.0001, "not played the year before: the whole share is new"
  end

  test "the last three months and the three before them" do
    site = Site.new(period: "3m")

    assert_equal [@lisbon.id], site.events.map(&:id)
    assert(site.commanders.all? { |row| row.move.nil? }, "no tournament in the three months before")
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

  test "latest champions: the newest tournaments first, each with its winner" do
    champions = Site.new(period: "all").champions

    assert_equal(["Lisbon Cup", "Madrid Clash", "Porto 2025"], champions.map { |row| row.event.name })
    assert_equal Metagame.new(@lisbon).champion.id, champions.first.entry.id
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

  test "colours: decks by their commanders' colour identity, unknown colours left out" do
    colours(KRAUM, %w[W U B R])
    colours(KINNAN, %w[U G])

    rows = Site.new(period: "all").colours

    assert_equal([[%w[U G], 5], [%w[W U B R], 3]], rows.map { |row| [row.colors, row.decks] })
    assert_in_delta 5 / 8.0, rows.first.share
    assert_equal %w[U G], Site.new(period: "all").commanders.first.colors
    assert_nil Site.new(period: "all").commanders.last.colors
  end

  test "no finished tournament: an empty page, nothing raised" do
    Event.where(id: [@lisbon, @madrid, @older].map(&:id)).update_all(state: Tournament.states[:swiss]) # rubocop:disable Rails/SkipsModelValidations
    site = Site.new({})

    assert_empty site.commanders
    assert_empty site.champions
    assert_empty site.cards
    assert_equal({ events: 0, decks: 0, commanders: 0, games: 0 }, site.figures)
    assert_equal "all", site.period
  end

  private

  def snapshot(*names)
    { "name" => "Deck", "cards" => names.map { |name| { "name" => name, "scryfall_id" => "id-#{name.parameterize}" } } }
  end

  def colours(name, colors)
    CommanderArt.create!(name_key: CommanderArt.key_for(name), card_names: name.split(" / "), artists: ["A"],
                         art_urls: ["https://img/a.jpg"], looked_up_at: Time.current, colors: colors)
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

  test "for an organizer the period before is not read, since their page shows no change" do
    given = { period: "2026" }
    assert_not_nil Site.new(given).commanders.first.move
    assert_nil Site.new(given, organizer: event_organizers(:standard_organizer)).commanders.first.move
  end

  test "for an organizer: what an admin left out and formats that do not count stay out" do
    mine = event_organizers(:standard_organizer)
    @lisbon.update_columns(metagame_excluded: true) # rubocop:disable Rails/SkipsModelValidations
    @madrid.update_columns(game_format: "casual") # rubocop:disable Rails/SkipsModelValidations

    assert_equal [@older], Site.new({ period: "all" }, organizer: mine).events
  end
end
