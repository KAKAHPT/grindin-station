# frozen_string_literal: true

require "test_helper"

# A circuit's Metagame tab (2026-12-11): the site Metagame page's layout, from the circuit's own finished
# tournaments; part of the `metagame` module. No filters there (2026-12-20): a circuit is already its own period.
class CircuitMetagameTest < ActionDispatch::IntegrationTest
  include MetagameWorld

  KINNAN = "Kinnan, Bonder Prodigy"
  TIVIT = "Tivit, Seller of Secrets"

  setup do
    clear_finished_tournaments
    @circuit = circuits(:standard_circuit)
    @inside = finished_tournament(at: 1.month.ago, country: "PT", name: "Circuit Stop",
                                  commanders: [KINNAN, KINNAN, TIVIT] + ([nil] * 5))
    @inside.update_columns(circuit_id: @circuit.id) # rubocop:disable Rails/SkipsModelValidations
    @outside = finished_tournament(at: 2.months.ago, country: "ES", name: "Elsewhere", commanders: [TIVIT] * 8)
  end

  teardown { Features.settings = nil }

  test "the tab adds up only the circuit's tournaments, under the circuit's banner" do
    get metagame_circuit_path(@circuit)

    assert_response :success
    assert_select "[data-circuit-hero] h1", text: @circuit.name
    assert_select "nav[data-circuit-views] a[aria-current=page]", text: "Metagame"
    assert_select "nav[data-circuit-views] a[href=?]", circuit_path(@circuit), text: "Circuit"
    assert_select "[data-site-metagame] h1", 0
    assert_select "[data-meta-line]", text: "3 decks in 1 tournament."
    assert_select "[data-meta-commander]:first-child [data-meta-name]", text: KINNAN
    assert_select "[data-site-metagame] form[data-filter-bar]", 0
    assert_not_includes response.body, "Elsewhere"
  end

  test "the winners and the cards are tabs here too, and lead to this address" do
    get metagame_circuit_path(@circuit, tab: "winners")

    assert_select "[data-meta-tabs] a[href=?]", metagame_circuit_path(@circuit, tab: "cards")
    assert_select "[data-meta-winner]", 1
    assert_select "[data-meta-winner]", text: /Circuit Stop/

    get metagame_circuit_path(@circuit, tab: "cards")
    assert_select "[data-meta-empty]", text: I18n.t("site_metagame.no_lists")
  end

  test "the circuit page's figures are written as they are" do
    get circuit_path(@circuit)

    assert_select "[data-circuit-points] [data-circuit-season]", text: /of 1 events played/
    assert_select "[data-controller~=count-up]", 0
  end

  test "no filters: the circuit is its own period, so every tournament of it counts, whatever the address asks" do
    @inside.update_columns(start_time: 3.years.ago) # rubocop:disable Rails/SkipsModelValidations

    get metagame_circuit_path(@circuit, period: Metagame::Site::RECENT, country: "ES", size: 64, q: "nobody")

    assert_select "[data-site-metagame] form[data-filter-bar]", 0
    assert_select "[data-site-metagame] [data-filter-fold-toggle]", 0
    assert_select "[data-meta-line]", text: "3 decks in 1 tournament."
    assert_select "[data-meta-commander]:first-child [data-meta-name]", text: KINNAN
  end

  test "/metagame keeps its filters" do
    get metagame_path

    assert_select "form[data-filter-bar][action=?]", metagame_path
  end

  test "a circuit without a finished tournament says so" do
    @inside.update_columns(circuit_id: nil) # rubocop:disable Rails/SkipsModelValidations

    get metagame_circuit_path(@circuit)

    assert_response :success
    assert_select "[data-meta-empty]", text: I18n.t("site_metagame.empty_circuit")
  end

  test "the circuit page links to the tab" do
    get circuit_path(@circuit)

    assert_select "nav[data-circuit-views] a[aria-current=page]", text: "Circuit"
    assert_select "nav[data-circuit-views] a[href=?]", metagame_circuit_path(@circuit), text: "Metagame"
  end

  test "with the module off: no tab, and its address is not found" do
    Features.settings = Features.settings.merge(metagame: false)

    get circuit_path(@circuit)
    assert_select "nav[data-circuit-views]", 0

    get metagame_circuit_path(@circuit)
    assert_response :not_found
  end
end
