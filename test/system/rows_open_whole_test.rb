# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-24 (points 21 to 23): a row or card opens its page from anywhere, not only from the name, and what has
# its own click (Register, the bookmark, the organizer, Edit, a menu) stays above the link laid over it.
class RowsOpenWholeTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength
  # What a click reaches at a place of the box (fractions of its width and height): the address of the link there.
  AT = <<~JS
    ((box, x, y) => {
      box.scrollIntoView({ block: "center" });
      const r = box.getBoundingClientRect();
      const link = document.elementFromPoint(r.left + r.width * x, r.top + r.height * y)?.closest("a");
      return link && new URL(link.href).pathname;
    })(arguments[0], arguments[1], arguments[2])
  JS

  # Whether a click in the middle of the element reaches the element itself.
  REACHED = <<~JS
    ((el) => {
      el.scrollIntoView({ block: "center" });
      const r = el.getBoundingClientRect();
      return el.contains(document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2));
    })(arguments[0])
  JS

  setup do
    @organizer = event_organizers(:standard_organizer)
    @event = TournamentBuilder.build(players: 4, organizer: @organizer, state: :registration_open)
  end

  teardown { page.driver.browser.manage.window.resize_to(1280, 960) }

  { "a computer" => nil, "a phone" => { width: 390, height: 844 } }.each do |name, size|
    test "an Events list row opens the event from anywhere on #{name}" do
      sign_in_as users(:player_one)
      use_phone_viewport(**size) if size
      visit events_path(view: "list")
      row = find("[data-event-row][data-upcoming-event='#{@event.slug}']")

      assert_opens play_event_path(@event.slug), row, [[0.5, 0.97], [0.98, 0.5], [0.02, 0.5]]
      assert_reached row, "[data-register]", ".save-btn"
    end
  end

  test "an organizer's card opens their page from anywhere, and the next event keeps its own link" do
    @organizer.user.update!(handle: "the-organizer")
    visit organizers_path
    card = find("[data-organizer='the-organizer']")

    assert_opens organizer_profile_path("the-organizer"), card, [[0.02, 0.1], [0.5, 0.95], [0.97, 0.5]]
    assert_reached card, "[data-organizer-next] a"
  end

  { "a computer" => nil, "a phone" => { width: 390, height: 844 } }.each do |name, size|
    test "My events rows open the event from anywhere on #{name}, and Drop and the bookmark keep their clicks" do
      user = users(:player_one)
      Registrations::Enroll.call(event: @event, player: user.player)
      saved = TournamentBuilder.build(players: 4, organizer: @organizer, state: :registration_open)
      saved.update!(address: "Rua Augusta 1, Lisboa")
      SavedEvent.create!(user: user, event: saved)
      sign_in_as user
      use_phone_viewport(**size) if size

      visit my_events_path(view: "list")
      row = find("[data-my-row='#{@event.slug}']")
      assert_opens play_event_path(@event.slug), row, [[0.05, 0.3], [0.5, 0.97], [0.985, 0.5]]
      assert_reached row, "[data-my-drop]"

      visit my_events_path(show: "saved", view: "list")
      row = find("[data-my-row='#{saved.slug}']")
      assert_opens play_event_path(saved.slug), row, [[0.05, 0.3], [0.5, 0.97]]
      assert_reached row, ".save-btn"
      assert_equal "Lisboa", row.find(".me-name small").text, "a tournament's row says only the town"
    end
  end

  test "on a phone a featured box and a Road line open the event from anywhere" do
    @event.update_columns(featured: true, road_ticket_count: 3) # rubocop:disable Rails/SkipsModelValidations
    use_phone_viewport(width: 390, height: 844)
    visit events_path
    assert_opens play_event_path(@event.slug), find("[data-featured-event='#{@event.slug}']"), [[0.1, 0.5], [0.9, 0.9]]

    visit road_path
    assert_opens play_event_path(@event.slug), find("[data-road-event='#{@event.id}']"), [[0.05, 0.2], [0.95, 0.5]]
  end

  test "Organizer mode's rows and cards open from anywhere, and the menu and Edit keep their clicks" do
    circuit = Circuit.create!(name: "Rows Circuit", event_organizer: @organizer)
    league = LeagueBuilder.build(players: 4, organizer: @organizer)
    sign_in_as @organizer.user
    visit organizer_root_path
    row = find("[data-dashboard-part=upcoming] tr[data-event='#{@event.id}']")
    assert_opens organizer_tournament_path(@event), row, [[0.6, 0.5], [0.8, 0.9]]
    assert_reached row, ".seat-more"
    assert_opens organizer_circuit_path(circuit), find("tr[data-circuit='#{circuit.id}']"), [[0.9, 0.5]]

    { organizer_tournaments_path => ["card_tournament_#{@event.id}", organizer_tournament_path(@event)],
      organizer_leagues_path => ["card_league_#{league.id}", organizer_league_path(league)],
      organizer_circuits_path => ["card_circuit_#{circuit.id}", organizer_circuit_path(circuit)] }
      .each do |list, (id, path)|
      visit list
      card = find_by_id(id)
      assert_opens path, card, [[0.5, 0.1], [0.5, 0.95]]
      assert_reached card, ".btn"
    end
  end

  test "a tap anywhere on a league player's line opens the player's sheet" do
    league = LeagueBuilder.build(players: 4, organizer: @organizer)
    player = league.event_participants.first
    sign_in_as @organizer.user
    visit organizer_league_path(league, tab: "players")
    assert_opens organizer_league_player_path(league, player), find("[data-roster-player='#{player.id}']"),
                 [[0.05, 0.5], [0.5, 0.5]]
  end

  private

  def assert_opens(path, box, places)
    places.each { |x, y| assert_equal path, page.evaluate_script(AT, box, x, y), "at #{x}, #{y}" }
  end

  def assert_reached(box, *selectors)
    selectors.each do |selector|
      assert page.evaluate_script(REACHED, box.find(selector, match: :first)), "#{selector} is under the row's link"
    end
  end
end
