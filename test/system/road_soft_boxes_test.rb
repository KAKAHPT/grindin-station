# frozen_string_literal: true

require "application_system_test_case"

# The Road page's lists sit in one large, hardly seen box, and what stands beside the events in a fainter one (owner's
# option B, 2026-12-23). A "nothing here" sentence never sits inside a box.
class RoadSoftBoxesTest < ApplicationSystemTestCase
  CLEAR = "rgba(0, 0, 0, 0)"
  MAIN = "[data-road-events]"

  # rubocop:disable Rails/SkipsModelValidations -- a finished event and its dates are set by hand
  setup do
    @organizer = event_organizers(:standard_organizer)
    @upcoming = TournamentBuilder.build(players: 8, organizer: @organizer, state: :registration_open)
    @upcoming.update_columns(name: "Vila Nova Qualifier", address: "Rua 1, Vila Nova de Gaia", country: "PT",
                             road_ticket_count: 1, start_time: 20.days.from_now, end_time: 21.days.from_now)
    @played = TournamentBuilder.build(players: 8, organizer: @organizer, state: :finished)
    @played.update_columns(name: "Braga Qualifier", address: "Braga", country: "PT", road_ticket_count: 1,
                           start_time: 9.days.ago, end_time: 8.days.ago)
    winner = @played.event_participants.first
    winner.update_columns(final_position: 1, commander: "Kinnan, Bonder Prodigy")
    @played.road_tickets.create!(event_participant: winner, number: 1)
  end

  test "the events, the qualified players and what stands beside them each sit in one faint box" do
    [[1440, 900], [390, 844], [360, 740]].each do |width, height|
      use_phone_viewport(width: width, height: height)
      visit road_path
      assert_operator alpha(MAIN), :>, alpha(".rd-aside"), "the box beside the events is the fainter one"
      assert_operator alpha(".rd-aside"), :>, 0
      all(".rd-aside > section").each { |section| assert_equal CLEAR, section.native.css_value("background-color") }
      assert_no_sideways_scroll(width)

      visit road_path(tab: "qualified")
      assert_operator alpha("[data-road-qualified]"), :>, 0
      assert_no_sideways_scroll(width)
    end
  end

  # Owner, 2026-12-24: the switch is the list's title, on the rows' own left edge.
  test "Upcoming · Played starts where the rows start" do
    [[1440, 900], [390, 844]].each do |width, height|
      use_phone_viewport(width: width, height: height)
      visit road_path
      edges = page.evaluate_script(<<~JS)
        ["[data-road-show] a", ".rd-ev time"].map((one) => document.querySelector(one).getBoundingClientRect().left)
      JS
      assert_equal 1, edges.uniq.size, "#{width}: #{edges.inspect}"
    end
  end

  test "a town with a long name and the players out of the seats are read whole on a computer" do
    @upcoming.update_columns(participants_range: 4..256)
    use_phone_viewport(width: 1440, height: 900)
    visit road_path
    facts = all("#{MAIN} .rd-facts > span")
    assert_includes facts.last.text, "8/256"
    facts.each do |fact|
      assert_equal(*fact.evaluate_script("[this.clientWidth, this.scrollWidth]"), fact.text)
    end
  end

  test "with players qualified and no champion commander yet the box stays, without a sentence in it" do
    @played.event_participants.update_all(commander: nil)
    visit road_path
    assert_selector ".rd-aside [data-road-latest]"
    assert_no_selector ".rd-aside .rd-none"
    assert_operator alpha(".rd-aside"), :>, 0
  end

  test "with nothing to list there is no box round the sentence" do
    Event.where(id: [@upcoming.id, @played.id]).update_all(road_ticket_count: nil)
    visit road_path
    assert_selector "#{MAIN} .rd-none"
    [MAIN, ".rd-aside"].each { |place| assert_equal 0, alpha(place) }
    visit road_path(tab: "qualified")
    assert_equal 0, alpha("[data-road-qualified]")
  end

  # rubocop:enable Rails/SkipsModelValidations

  private

  def alpha(selector)
    color = find(selector).evaluate_script("getComputedStyle(this).backgroundColor")
    (color[/,\s*([\d.]+)\)\z/, 1] if color.start_with?("rgba")).to_f
  end

  def assert_no_sideways_scroll(width)
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, width
  end
end
