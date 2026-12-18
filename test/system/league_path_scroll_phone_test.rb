# frozen_string_literal: true

require "application_system_test_case"

# Owner on a phone, 2026-12-18: a league player's path with many games could not be scrolled to its end. The games
# sat in a box of their own (26rem) taller than the room left in the dialog, and that box kept the finger's scroll to
# itself, so its last games stayed under the dialog's bottom edge. In the dialog the path now scrolls as one, like a
# tournament's path; My round keeps its own box on the page.
class LeaguePathScrollPhoneTest < ApplicationSystemTestCase
  setup do
    @league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    @league.update!(result_confirmation: "none")
    @players = @league.event_participants.order(:created_at).to_a
    @winner = @players.first
    12.times do
      pod = LeagueBuilder.fill_table!(@league, @players)
      Results::Report.call(pod: pod, participant: @winner, type: "Win", winner: @winner)
    end
  end

  LAYOUT = <<~JS
    (() => {
      const d = document.querySelector("dialog[data-player-path-dialog]"), box = d.querySelector("[data-path-scroll]");
      d.scrollTop = d.scrollHeight;
      const last = [...d.querySelectorAll("[data-path-round]")].pop().getBoundingClientRect(), edge = d.getBoundingClientRect();
      return [box.scrollHeight - box.clientHeight, Math.round(last.bottom - edge.bottom), d.scrollHeight > d.clientHeight];
    })()
  JS

  [[390, 844], [360, 640]].each do |width, height|
    test "on a #{width} px phone a long league path scrolls to its last game in the dialog" do
      use_phone_viewport(width: width, height: height)
      visit league_path(@league, tab: "standings")
      find("[data-league-row='#{@winner.id}'] a[data-player-path]").click
      assert_selector "dialog[data-player-path-dialog][open] [data-path-round]", count: 12

      inner_overflow, past_edge, dialog_scrolls = page.evaluate_script(LAYOUT)
      assert_equal 0, inner_overflow, "the games box scrolls on its own inside the dialog"
      assert_operator past_edge, :<=, 0, "the last game stays under the dialog's bottom edge"
      assert dialog_scrolls
    end
  end

  test "My round keeps the games in their own box" do
    user = User.create!(name: @winner.name, email_address: "round-#{SecureRandom.hex(4)}@example.com",
                        password: "password123", confirmed_at: Time.current)
    @winner.update!(player: user.player)
    use_phone_viewport
    sign_in_as(user)
    visit league_path(@league, tab: "mine")

    box = find("[data-my-games] [data-path-scroll]")
    assert_operator box.evaluate_script("this.scrollHeight - this.clientHeight"), :>, 0
  end
end
