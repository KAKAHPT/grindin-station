# frozen_string_literal: true

require "application_system_test_case"

# Owner on a phone, 2026-12-21: the league Tables tab's sentence-and-button boxes float on the page like the
# nothing-here notes (test/system/empty_notes_no_box_test.rb).
class LeagueTablesNoBoxesTest < ApplicationSystemTestCase
  LOOK = <<~JS
    (sel) => [...document.querySelectorAll(sel)].map((el) => {
      const s = getComputedStyle(el);
      return { what: el.outerHTML.slice(0, 90), background: s.backgroundColor, image: s.backgroundImage,
               shadow: s.boxShadow, border: [s.borderTopWidth, s.borderRightWidth, s.borderBottomWidth, s.borderLeftWidth],
               blur: s.backdropFilter };
    })
  JS

  ROAD_SO_FAR = <<~JS
    (() => { const box = document.querySelector("[data-my-games]"), s = (el) => getComputedStyle(el);
             const stats = box.querySelector(".path-stats");
             return { title: s(box.querySelector(".card-title")).backgroundColor,
                      lines: [s(box.querySelector(".card-title")).borderBottomWidth,
                              s(stats).borderTopWidth, s(stats).borderBottomWidth,
                              ...[...stats.children].map((cell) => s(cell).borderLeftWidth)],
                      games: s(box.querySelector("[data-path-games] ol")).backgroundColor,
                      gamesEdge: s(box.querySelector("[data-path-games] ol")).boxShadow,
                      between: [...box.querySelectorAll(".path-step + .path-step")].map((row) => s(row).borderTopWidth) }; })()
  JS

  setup do
    @organizer = users(:organizer_user)
    @league = LeagueBuilder.build(players: 4, organizer: @organizer.event_organizer)
    participant = @league.event_participants.order(:created_at).first
    @player = User.create!(name: participant.name, email_address: "caixa-#{SecureRandom.hex(4)}@example.com",
                           password: "password123", confirmed_at: Time.current)
    participant.update!(player: @player.player)
  end

  # Owner on a phone, 2026-12-21 (later still): "still boxes in the leagues". The Tables tab's sentence-and-button
  # boxes (Open a table, Register to open or join tables, You are at a table, the suspension) float on the page too.
  test "phone and computer: the league Tables tab has no boxes" do
    visitor = User.create!(name: "Visitante", email_address: "visita-#{SecureRandom.hex(4)}@example.com",
                           password: "password123", confirmed_at: Time.current)
    seated = LeagueBuilder.build(players: 4, organizer: @organizer.event_organizer)
    sitter = seated.event_participants.order(:created_at).first
    sitter_user = User.create!(name: sitter.name, email_address: "senta-#{SecureRandom.hex(4)}@example.com",
                               password: "password123", confirmed_at: Time.current)
    sitter.update!(player: sitter_user.player)
    Leagues::Tables::Open.call(league: seated, participant: sitter)
    [[390, 844], [1280, 900]].each do |width, height|
      page.driver.browser.manage.window.resize_to(width, height)
      { @player => [@league, "[data-open-table]"],
        visitor => [@league, "[data-tables-visitor] [data-league-registration]"],
        sitter_user => [seated, "[data-go-to-mine]"] }.each do |user, (league, box)|
        sign_in_as(user)
        visit league_path(league, tab: "tables")
        assert_plain_box(box)
        sign_out_via_menu
      end
    end
  end

  test "the suspension note on Tables has no box" do
    entry = @league.event_participants.find_by(player: @player.player)
    entry.update!(suspended_until: 2.days.from_now, suspension_reason: "Atraso")
    use_phone_viewport
    sign_in_as(@player)
    visit league_path(@league, tab: "tables")
    assert_plain_box("[data-league-suspended]")
  end

  # Owner on a phone, 2026-12-21: My round's Road so far loses its outer box and title band, and the lines between
  # place, score, W-L-D and win rate; the games keep their own ground, without lines.
  test "Road so far: no outer box, no lines between the figures" do
    play_two_games
    [[390, 844], [1280, 900]].each_with_index do |(width, height), index|
      page.driver.browser.manage.window.resize_to(width, height)
      sign_in_as(@player) if index.zero?
      visit league_path(@league, tab: "mine")
      assert_plain_box("[data-my-games]")
      look = road_so_far_look
      assert_includes ["rgba(0, 0, 0, 0)", "transparent"], look["title"], width
      assert_equal ["0px"], look["lines"].uniq, width
      assert_not_includes ["rgba(0, 0, 0, 0)", "transparent"], look["games"], width
      # Later the same evening: no lines in the games' box either, neither its edge nor between the games.
      assert_equal "none", look["gamesEdge"], width
      assert_operator look["between"].size, :>=, 1
      assert_equal ["0px"], look["between"].uniq, width
    end
  end

  private

  def play_two_games
    @league.update!(result_confirmation: "none")
    players = @league.event_participants.order(:created_at).to_a
    2.times do
      pod = LeagueBuilder.fill_table!(@league, players.first(4))
      Results::Report.call(pod: pod, participant: players[0], type: "Win", winner: players[0])
    end
  end

  def road_so_far_look = page.evaluate_script(ROAD_SO_FAR)

  def assert_plain_box(selector)
    assert_selector selector
    look = page.evaluate_script("(#{LOOK})(#{selector.to_json})")
    assert_equal 1, look.size, selector
    assert_plain(look.first)
  end

  def sign_out_via_menu
    page.driver.browser.manage.delete_all_cookies
  end

  def assert_plain(note)
    assert_includes ["rgba(0, 0, 0, 0)", "transparent"], note["background"], note["what"]
    assert_equal %w[none none], note.values_at("image", "shadow"), note["what"]
    assert_equal %w[0px 0px 0px 0px], note["border"], note["what"]
    assert_includes ["none", nil, ""], note["blur"], note["what"]
  end
end
