# frozen_string_literal: true

require "test_helper"

# A circuit's Metagame tab (owner, 2026-12-11): the site Metagame page's layout, from the circuit's own finished
# tournaments; part of the `metagame` module. No filters there (owner, 2026-12-20): a circuit is already its own period.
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
    assert_select "[data-site-metagame] header[data-list-header]", 0
    assert_select "[data-meta-totals] [data-total=events] b", text: "1"
    assert_select "[data-meta-totals] [data-total=decks] b", text: "3"
    assert_select "[data-podium-place='1'] [data-meta-name]", text: KINNAN
    assert_select "[data-site-metagame] form[data-filter-bar]", 0
    assert_not_includes response.body, "Elsewhere"
  end

  test "figures are written as they are here, on /metagame and on the circuit page (owner on a phone, 2026-12-17)" do
    get metagame_circuit_path(@circuit)

    assert_select "[data-meta-totals] [data-total=events] b", text: "1"
    assert_select "[data-site-metagame] [data-controller~=count-up]", 0
    assert_select "[data-site-metagame] [data-count-up-target]", 0

    get metagame_path

    assert_select "[data-controller~=count-up]", 0
    assert_select "[data-count-up-target]", 0

    get circuit_path(@circuit)

    assert_select "[data-circuit-points] [data-circuit-season]", text: /of 1 events played/
    assert_select "[data-controller~=count-up]", 0
    assert_select "[data-count-up-target]", 0
  end

  test "no filters: the circuit is its own period, so every tournament of it counts, whatever the address asks" do
    @inside.update_columns(start_time: 3.years.ago) # rubocop:disable Rails/SkipsModelValidations

    get metagame_circuit_path(@circuit, period: Metagame::Site::RECENT, country: "ES", size: 64)

    assert_select "[data-site-metagame] form[data-filter-bar]", 0
    assert_select "[data-site-metagame] [data-filter-fold-toggle]", 0
    assert_select "#sm-commanders small", text: "share of the decks with a commander · #{@circuit.name}"
    assert_select "[data-meta-totals] [data-total=events] b", text: "1"
    assert_select "[data-podium-place='1'] [data-meta-name]", text: KINNAN
  end

  test "/metagame keeps its filters" do
    get metagame_path

    assert_select "form[data-filter-bar][action=?]", metagame_path
    assert_select "[data-meta-totals]"
  end

  test "a circuit without a finished tournament says so" do
    @inside.update_columns(circuit_id: nil) # rubocop:disable Rails/SkipsModelValidations

    get metagame_circuit_path(@circuit)

    assert_response :success
    assert_select "[data-meta-empty]"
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
