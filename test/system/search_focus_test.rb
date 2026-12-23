# frozen_string_literal: true

require "application_system_test_case"

# A search box in use wears a very faint gold: its edge and its magnifying glass (owner, 2026-12-22), on every page
# with one, on phones and computers. Left again, it is as it was.
class SearchFocusTest < ApplicationSystemTestCase
  GOLD = /\brgba?\(236, 184, 84/

  setup do
    @tournament = TournamentBuilder.build(players: 12, organizer: event_organizers(:standard_organizer))
    @tournament.rounds.create!(type: SwissRound, number: 1).update!(published: true, started_at: Time.current)
  end

  # What a reader sees of the first search box shown: its edge (the box's own or the one around it) and its glass.
  LOOK = <<~JS
    (() => {
      const ring = (style) => style.outlineStyle === "none" || style.outlineColor === "rgba(0, 0, 0, 0)" ? "" : "solid " + style.outlineColor;
      const input = [...document.querySelectorAll("input[type=search]")].find((box) => box.offsetParent);
      const wrapper = input.closest("label.odt-search, form[data-filter-bar] > label, label:has(> [data-judge-search])");
      const around = getComputedStyle(wrapper || input);
      const near = input.closest("label, [data-player-search], form, .relative");
      const icon = near?.querySelector("svg");
      return { edge: around.borderTopWidth === "0px" ? around.boxShadow : around.borderTopColor,
               icon: icon && getComputedStyle(icon).color, outline: ring(getComputedStyle(input)),
               shadow: around.boxShadow };
    })()
  JS

  def look = page.evaluate_script(LOOK)

  def assert_faint_gold(path, icon: true)
    visit path
    assert_selector "input[type=search]", visible: :visible
    before = look
    first("input[type=search]", visible: :visible).click
    assert_gold(path, icon)
    page.execute_script("document.activeElement.blur()")
    wait_for_look { |now| assert_equal before, now, "#{path}: as it was once left" }
  end

  def assert_gold(path, icon)
    wait_for_look do |now|
      assert_match GOLD, now["edge"], "#{path}: the edge"
      assert_match GOLD, now["icon"], "#{path}: the magnifying glass" if icon
      assert_no_match(/255, 255, 255|solid/, now.values_at("shadow", "outline").join(" "), "#{path}: no white ring too")
    end
  end

  # The colours fade in.
  def wait_for_look
    page.document.synchronize(3) do
      yield look
    rescue Minitest::Assertion => e
      raise Capybara::ExpectationNotMet, e.message
    end
  end

  test "the public pages, on a computer and on a phone" do
    pages = [events_path, circuits_path, rankings_path, organizers_path,
             play_standings_path(@tournament.slug), play_pairings_path(@tournament.slug)]
    pages.each { |path| assert_faint_gold(path) }
    use_phone_viewport(width: 390, height: 800)
    pages.each { |path| assert_faint_gold(path) }
  end

  test "Organizer mode and the admin area" do
    user = users(:organizer_user)
    user.update!(admin: true)
    sign_in_as(user)
    [organizer_root_path, organizer_tournament_event_participants_path(@tournament, layout: "application"),
     organizer_tournament_round_path(@tournament, @tournament.rounds.last),
     organizer_tournament_judge_calls_path(@tournament)].each { |path| assert_faint_gold(path) }
    assert_faint_gold(admin_events_path, icon: false)
  end

  test "my events" do
    sign_in_as(users(:player_one))
    assert_faint_gold(my_events_path, icon: false)
  end
end
