# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-24 (point 16): no box, field or quiet button keeps the old light grey (#3f454d, #464b51 and their
# edges) on any page, phones included. The live counter keeps its own look and is not on these pages.
class NoOldGreyTest < ApplicationSystemTestCase
  OLD = %w[#3f454d #464b51 #49505a #4d5359 #59626d #5f6670 #525962 #717985 #717984 #5f6771].freeze

  # Every element drawn on the page (closed windows and menus opened first) painted or edged in one of the old greys.
  FIND = <<~JS.freeze
    ((old) => {
      const rgb = old.map((h) => "rgb(" + [1, 3, 5].map((i) => parseInt(h.slice(i, i + 2), 16)).join(", ") + ")");
      document.querySelectorAll("details").forEach((d) => { d.open = true; });
      document.querySelectorAll("dialog").forEach((d) => d.setAttribute("open", ""));
      return [...document.querySelectorAll("body *")].filter((e) => {
        if (!e.getClientRects().length) return false;
        const s = getComputedStyle(e);
        const paint = [s.backgroundColor, s.backgroundImage, parseFloat(s.borderTopWidth) ? s.borderTopColor : ""].join(" ");
        return rgb.some((c) => paint.includes(c));
      }).map((e) => e.tagName + "." + e.className).slice(0, 8);
    })(#{OLD.to_json})
  JS

  setup do
    organizer = event_organizers(:standard_organizer)
    @open = TournamentBuilder.build(players: 4, organizer: organizer, state: :registration_open)
    @open.update_columns(featured: true) # rubocop:disable Rails/SkipsModelValidations
    @running = TournamentBuilder.build(players: 8, organizer: organizer)
    @running.rounds.create!(type: SwissRound, number: 1).update!(published: true, started_at: 1.hour.ago)
    @league = LeagueBuilder.build(players: 4, organizer: organizer)
  end

  teardown { page.driver.browser.manage.window.resize_to(1280, 960) }

  { "a computer" => nil, "a phone" => { width: 390, height: 844 } }.each do |name, size|
    test "no old light grey on #{name}" do
      sign_in_as users(:player_one)
      use_phone_viewport(**size) if size
      paths.each do |path|
        visit path
        assert_selector "main"
        assert_empty old_greys, "#{path} still has the old light grey"
      end
    end
  end

  private

  def paths
    [events_path, events_path(view: "list"), my_events_path, circuits_path, organizers_path, rankings_path, feed_path,
     decks_path, account_path, play_event_path(@open.slug), play_pairings_path(@running.slug),
     play_standings_path(@running.slug), league_path(@league, tab: "standings")]
  end

  def old_greys = page.evaluate_script(FIND)
end
