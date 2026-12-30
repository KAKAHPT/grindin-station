# frozen_string_literal: true

require "application_system_test_case"

# The format of a new tournament in two steps: Commander or 1v1, then the formats of that one.
class FormatKindsTest < ApplicationSystemTestCase
  FORMAT = "tournament[game_format]"
  COMMANDER = ["cEDH", "Bracket 4", "Bracket 3", "Bracket 2", "Bracket 1", "Casual"].freeze
  DUELS = %w[Standard Pioneer Modern Legacy Vintage Pauper].freeze

  setup { sign_in_as(users(:organizer_user)) }

  test "Commander first; 1v1 brings its own formats and fields, and each keeps what was picked in it" do
    [390, 360].product(%w[en pt es]).each do |width, locale|
      use_phone_viewport(width: width)
      visit new_organizer_tournament_path(locale: locale)
      assert_equal ["Commander", "1v1"], all("[data-format-kinds] label").map(&:text)
      assert_select FORMAT, options: COMMANDER, selected: "cEDH"
      assert_no_field "tournament[match_games]"

      select "Casual", from: FORMAT
      pick "1v1"
      assert_select FORMAT, options: DUELS, selected: "Standard"
      assert_field "tournament[match_games]"
      assert_field "tournament[points_win]", with: "3", visible: :all
      select "Legacy", from: FORMAT

      pick "Commander"
      assert_select FORMAT, options: COMMANDER, selected: "Casual"
      assert_no_field "tournament[match_games]"
      assert_field "tournament[points_win]", with: "7", visible: :all
      pick "1v1"
      assert_select FORMAT, options: DUELS, selected: "Legacy"
      assert_operator find("[data-format-kinds] .seg").evaluate_script("this.getBoundingClientRect().right"), :<, width
    end
  end

  test "a 1v1 tournament that could not be created comes back as 1v1, and is created so" do
    visit new_organizer_tournament_path
    pick "1v1"
    select "Modern", from: FORMAT
    fill_in "tournament[name]", with: "Modern Night"
    set_time "start_time", "2027-02-01T18:00"
    set_time "end_time", "2027-01-01T18:00"
    find("[data-new-event] form [type=submit], form[data-controller~=format-fields] [type=submit]", match: :first).click

    assert_selector "[role=alert]"
    assert_checked_field "format_kind", with: "one_v_one", visible: :all
    assert_select FORMAT, options: DUELS, selected: "Modern"
    set_time "end_time", "2027-02-02T18:00"
    find("form[data-controller~=format-fields] [type=submit]", match: :first).click
    assert_no_selector "[role=alert]"
    created = Tournament.find_by!(name: "Modern Night")
    assert_equal %w[one_v_one modern], [created.format, created.game_format]
  end

  # A browser going back puts the format back in the select, with the rest of the page as the server drew it.
  test "a form that opens with a 1v1 format already in the select shows that kind's fields" do
    visit new_organizer_tournament_path
    execute_script(<<~JS)
      const form = document.querySelector("form[data-controller~=format-fields]");
      const fresh = form.cloneNode(true);
      fresh.querySelector("[name='tournament[game_format]']").replaceChildren(new Option("Modern", "modern"));
      form.replaceWith(fresh);
    JS

    assert_field "tournament[match_games]"
    assert_no_field "tournament[pairing_mode]"
    assert_checked_field "format_kind", with: "one_v_one", visible: :all
    assert_selector "[name='tournament[top_cut_size]'] option", text: "Top 8", visible: :all
  end

  test "a saved tournament keeps its kind, so there is only the format" do
    event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                    state: :registration_open)
    visit edit_organizer_tournament_path(event)
    assert_no_selector "[data-format-kinds]"
    assert_select FORMAT, options: COMMANDER, selected: "cEDH"
  end

  private

  def pick(kind) = find("[data-format-kinds] label", text: kind).click

  def set_time(field, value)
    page.execute_script("document.getElementsByName(arguments[0])[0].value = arguments[1]", "tournament[#{field}]",
                        value)
  end
end
