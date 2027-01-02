# frozen_string_literal: true

require "application_system_test_case"

# A player's path is the name, the figures and a line per round or game, with no picture and no box around the lines. A
# line opens its table, seat by seat. The same in a tournament's standings, a league's standings and My round.
class PlayerPathLinesTest < ApplicationSystemTestCase
  LOOK = <<~JS
    (root) => { const box = document.querySelector(root), s = (el) => getComputedStyle(el);
      const rows = [...box.querySelectorAll("[data-path-round]")].filter((row) => row.checkVisibility());
      const left = (el) => Math.round(el.getBoundingClientRect().left), edge = box.getBoundingClientRect();
      return { rows: rows.length, pictures: box.querySelectorAll("img").length,
               list: [s(rows[0].parentElement).backgroundColor, s(rows[0].parentElement).boxShadow],
               lefts: [...new Set([box.querySelector("[data-path-stats] b"), ...rows.map((r) => r.querySelector("b"))].map(left))].length,
               outside: [...box.querySelectorAll("[data-path-games] *")].filter((el) => el.checkVisibility() &&
                          el.getBoundingClientRect().right > edge.right + 1).length,
               overlap: rows.filter((row) => row.querySelector(".path-what").getBoundingClientRect().right >
                          row.querySelector(".path-result").getBoundingClientRect().left).length }; }
  JS
  LONG = "Maximiliano Bartolomeu Vasconcelos de Albuquerque"

  setup do
    @league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    @league.update!(result_confirmation: "none")
    players = @league.event_participants.order(:created_at).to_a
    @user = User.create!(name: LONG, email_address: "lines-#{SecureRandom.hex(4)}@example.com",
                         password: "password123", confirmed_at: Time.current)
    players[0].update!(player: @user.player)
    players[1].player.user.update!(name: LONG.reverse.capitalize)
    12.times do |n|
      pod = LeagueBuilder.fill_table!(@league, players)
      winner = players[n % 3]
      Results::Report.call(pod: pod, participant: winner, type: "Win", winner: winner)
    end
    @me = players[0]
  end

  { en: [320, 640], es: [390, 844], pt: [820, 1180] }.each do |locale, (width, height)|
    test "My round and the standings' window at #{width} px in #{locale}" do
      use_phone_viewport(width: width, height: height)
      sign_in_as(@user)
      visit league_path(@league, tab: "mine", locale: locale)
      assert_lines("[data-my-games]", 10)
      find("[data-path-all] summary").click
      assert_lines("[data-my-games]", 12)
      assert_table_opens("[data-my-games]")

      visit league_path(@league, tab: "standings", locale: locale)
      find("[data-league-row='#{@me.id}'] a[data-player-path]").click
      assert_lines("dialog[data-player-path-dialog][open]", 12)
      assert_table_opens("dialog[data-player-path-dialog][open]")
      assert_last_game_in_reach
      assert_close_clear_of_the_name
    end
  end

  test "someone else's game leaves the table that is open as it is" do
    sign_in_as(@user)
    visit league_path(@league, tab: "mine")
    find("[data-path-round='12'] summary").click
    assert_selector "[data-path-round='12'] [data-path-seat]", count: 4
    page.execute_script("Turbo.session.refresh(location.href)")
    sleep 0.6

    assert_selector "[data-path-round='12'] [data-path-seat]", count: 4
  end

  private

  def assert_lines(root, count)
    assert_selector "#{root} [data-path-round]", count: count
    look = page.evaluate_script("(#{LOOK})(#{root.to_json})")
    expected = { "rows" => count, "pictures" => 0, "list" => ["rgba(0, 0, 0, 0)", "none"], "lefts" => 1,
                 "outside" => 0, "overlap" => 0 }
    assert_equal expected, look
  end

  def assert_table_opens(root)
    within(root) do
      assert_no_selector "[data-path-seat]"
      first("[data-path-round] summary").click
      assert_selector "[data-path-seat]", count: 4
      assert_selector "[data-path-seat] .path-won", count: 1
      assert_selector "[data-path-seat] b", text: LONG, count: 1
    end
  end

  # The window scrolls as one, down to its last game.
  def assert_last_game_in_reach
    past_edge = page.evaluate_script(<<~JS)
      (() => { const d = document.querySelector("dialog[open]"); d.scrollTop = d.scrollHeight;
               const last = [...d.querySelectorAll("[data-path-round]")].pop().getBoundingClientRect();
               d.scrollTop = 0; return Math.round(last.bottom - d.getBoundingClientRect().bottom); })()
    JS
    assert_operator past_edge, :<=, 0
  end

  def assert_close_clear_of_the_name
    name, close = page.evaluate_script(<<~JS)
      [document.querySelector("dialog[open] h3"), document.querySelector("dialog[open] [data-path-close]")]
        .map((el) => { const r = el.getBoundingClientRect(); return [r.left, r.right]; })
    JS
    assert_operator name.last, :<=, close.first
    sideways = page.evaluate_script("(() => { const d = document.querySelector('dialog[open]'); " \
                                    "return d.scrollWidth - d.clientWidth })()")
    assert_equal 0, sideways, "the window does not move sideways"
  end
end
