# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-13: My round's Road so far still showed the old cards (a coloured card per game on a timeline) while
# the Player path dialog had moved to the new look's table (option D): the four figures between two lines, then the
# games as rows of one glass box divided by thin lines, the result as a coloured word, the texts white. The Road so far
# is the same path, so it wears the same look, on computers and phones.
class RoadSoFarLookTest < ApplicationSystemTestCase
  LOOK = <<~JS
    (() => {
      const box = document.querySelector("[data-my-games]");
      const steps = [...box.querySelectorAll(".path-step")];
      const style = (el) => getComputedStyle(el);
      return {
        steps: steps.length,
        stepGround: style(steps[0]).backgroundColor,
        stepShadow: style(steps[0]).boxShadow,
        divider: style(steps[1]).borderTopStyle,
        dots: [...box.querySelectorAll("[data-path-dot]")].filter((dot) => dot.offsetParent).length,
        list: style(box.querySelector("[data-path-games] ol")).backgroundColor,
        win: style(box.querySelector("[data-path-result='win']")).color,
        with: style(box.querySelector(".path-step p.text-muted")).color
      };
    })()
  JS

  setup do
    @league = LeagueBuilder.build(players: 6, organizer: users(:organizer_user).event_organizer)
    @league.update!(result_confirmation: "none")
    players = @league.event_participants.order(:created_at).to_a
    @user = User.create!(name: players[0].name, email_address: "road-look-#{SecureRandom.hex(4)}@example.com",
                         password: "password123", confirmed_at: Time.current)
    players[0].update!(player: @user.player)
    [[[0, 1, 2, 3], 0], [[0, 2, 4, 5], 2], [[0, 1, 3, 5], 0]].each do |seats, winner|
      pod = LeagueBuilder.fill_table!(@league, seats.map { |n| players[n] })
      Results::Report.call(pod: pod, participant: players[winner], type: "Win", winner: players[winner])
    end
  end

  test "on a computer the Road so far is the Player path's table" do
    page.driver.browser.manage.window.resize_to(1280, 1000)
    sign_in_as(@user)
    visit league_path(@league, tab: "mine")
    assert_table_look
  end

  test "on a phone the Road so far is the Player path's table" do
    use_phone_viewport(width: 390, height: 844)
    sign_in_as(@user)
    visit league_path(@league, tab: "mine")
    assert_table_look
  end

  private

  def assert_table_look
    assert_selector "[data-my-games] .path-step", count: 3
    expected = { "stepGround" => "rgba(0, 0, 0, 0)", "stepShadow" => "none", "divider" => "none", "dots" => 0,
                 "list" => "rgba(40, 45, 51, 0.84)", "win" => "rgb(127, 217, 164)", "with" => "rgb(255, 255, 255)" }
    # A game is a row (no card ground, no shadow), no timeline dots, the games in one glass box, the result as a
    # coloured word, the texts white; since 2026-12-21 (owner on a phone) no lines between the games here.
    assert_equal expected, page.evaluate_script(LOOK).except("steps")
  end
end
