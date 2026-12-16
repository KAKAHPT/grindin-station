# frozen_string_literal: true

require "application_system_test_case"

# Owner's design of 2026-12-16: under the head card, Events per month (with its legend and, centred in the room under
# it, the feats as hexagon stickers) beside the most played commanders, floating with no box; one under the other on
# phones. Five stickers in view, the rest behind +N; a sticker's name under the mouse or on a tap, inside the screen;
# the Tournaments · Leagues switch shows that kind's feats.
class ProfileFeatsTest < ApplicationSystemTestCase
  STICKERS = <<~JS
    (() => {
      const box = (el) => el.getBoundingClientRect();
      const feats = document.querySelector("[data-feats][data-kind=tournament]");
      const shown = [...feats.querySelectorAll("li[data-feat]")].filter((li) => box(li).width > 0);
      const row = box(feats.querySelector(".pf-feat-row"));
      const activity = box(document.querySelector("[data-profile-activity]"));
      const more = feats.querySelector("[data-feats-more]");
      return { shown: shown.length, more: more.textContent.trim(), expanded: more.getAttribute("aria-expanded"),
               centre: Math.abs((row.left + row.right) / 2 - (activity.left + activity.right) / 2),
               underLegend: row.top >= box(document.querySelector("[data-months-legend]")).bottom,
               commandersTop: box(document.querySelector(".pf-cmds")).top, activityTop: activity.top,
               activityBottom: activity.bottom,
               sideways: document.documentElement.scrollWidth > window.innerWidth };
    })()
  JS
  # One sticker always in view, one behind the +N.
  TAPPED = %w[month_streak commanders].freeze
  NAME = <<~JS
    (key => {
      const name = document.querySelector(`[data-feats]:not([hidden]) li[data-feat=${key}] .pf-feat-name`);
      const r = name.getBoundingClientRect();
      return { visible: getComputedStyle(name).visibility, left: r.left, right: r.right, width: innerWidth };
    })
  JS

  setup do
    @user = User.create!(name: "Rita Grind", handle: "rita", email_address: "rita@example.com", password: "password123")
    { 9 => "Kinnan, Bonder Prodigy", 10 => "Tymna the Weaver", 11 => "Najeela, the Blade-Blossom",
      12 => "Kinnan, Bonder Prodigy" }.each { |month, commander| won_tournament(month, commander) }
    league = LeagueBuilder.build(players: 3, organizer: event_organizers(:standard_organizer), state: :finished,
                                 start_time: Time.zone.local(2026, 11, 20, 14))
    league.event_participants.create!(player: @user.player, accepted_terms: true).update_columns(final_position: 1) # rubocop:disable Rails/SkipsModelValidations
  end

  test "on a computer: beside the commanders, centred under the legend, five in view and the rest behind +N" do
    visit profile_path("rita")
    look = page.evaluate_script(STICKERS)
    extra = all("[data-feats][data-kind=tournament] li[data-feat]", visible: :all).size - 5

    assert_operator extra, :>, 0, "the player has more than five feats"
    assert_in_delta look["activityTop"], look["commandersTop"], 2, "events per month and the commanders side by side"
    assert_equal 5, look["shown"]
    assert_equal "+#{extra}", look["more"]
    assert_operator look["centre"], :<=, 2, "the stickers are not centred"
    assert look["underLegend"], "the stickers are not under the legend"

    find("[data-feats-more]").click
    look = page.evaluate_script(STICKERS)
    assert_equal [5 + extra, "−", "true"], look.values_at("shown", "more", "expanded")
    find("[data-feats-more]").click
    assert_equal [5, "+#{extra}"], page.evaluate_script(STICKERS).values_at("shown", "more")

    find("li[data-feat=month_streak] .pf-feat-btn").hover
    assert_equal "visible", page.evaluate_script("#{NAME}('month_streak')")["visible"], "the name under the mouse"
  end

  test "on phones: one under the other, a tapped sticker's name inside the screen, nothing sideways" do
    [[390, 844], [360, 780]].each do |width, height|
      use_phone_viewport(width: width, height: height)
      visit profile_path("rita", locale: :es)
      look = page.evaluate_script(STICKERS)

      assert_operator look["commandersTop"], :>=, look["activityBottom"] - 1, "commanders not under (#{width})"
      TAPPED.each do |key|
        find("[data-feats-more]").click if key == "commanders" && !find("li[data-feat=#{key}]", visible: :all).visible?
        find("li[data-feat=#{key}] .pf-feat-btn").click
        name = page.evaluate_script("#{NAME}('#{key}')")
        assert_equal "visible", name["visible"], "a tap shows the name (#{width}, #{key})"
        assert_operator name["left"], :>=, 0, "the name leaves the screen (#{width}, #{key})"
        assert_operator name["right"], :<=, name["width"], "the name leaves the screen (#{width}, #{key})"
      end
      assert_not page.evaluate_script(STICKERS)["sideways"], "the page scrolls sideways (#{width})"
    end
  end

  test "the Tournaments · Leagues switch shows that kind's feats" do
    visit profile_path("rita")
    assert_selector "[data-feats][data-kind=tournament]", visible: :visible
    assert_selector "[data-feats][data-kind=league]", visible: :hidden

    find("[data-profile-kinds] button[data-kind=league]").click
    assert_selector "[data-feats][data-kind=league] li[data-feat=wins]", visible: :visible
    assert_selector "[data-feats][data-kind=tournament]", visible: :hidden
  end

  private

  # A tournament the player won at their table, in the given month of 2026.
  def won_tournament(month, commander)
    event = TournamentBuilder.build(players: 3, organizer: event_organizers(:standard_organizer), state: :swiss)
    me = event.event_participants.create!(player: @user.player, accepted_terms: true, commander: commander)
    event.update_columns(start_time: Time.zone.local(2026, month, 10, 14), swiss_rounds_count: 1, top_cut_size: 0) # rubocop:disable Rails/SkipsModelValidations
    round = event.rounds.create!(type: SwissRound, number: 1)
    TournamentBuilder.play_round!(event, winners: { 1 => seat_of(round, me) })
    me.update_columns(final_position: 1) # rubocop:disable Rails/SkipsModelValidations
    event.update_column(:state, :finished) # rubocop:disable Rails/SkipsModelValidations
  end

  # The player's place at table 1, which play_round! takes as the winner.
  def seat_of(round, participant)
    round.pods.find_by!(number: 1).seatings.to_a.index { |seating| seating.event_participant_id == participant.id }
  end
end
