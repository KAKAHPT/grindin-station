# frozen_string_literal: true

require "application_system_test_case"
require_relative "../support/team_world"

# A team's public page and its editor, as people see and use them on a phone and on a computer.
class TeamPublicPageSystemTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength -- one test per case
  include TeamWorld

  WIDTHS = [320, 360, 390, 768, 1024, 1440].freeze
  LOCALES = %w[en pt es].freeze
  # A name that fills the field, a sentence of some lines and the six links: what the page must hold.
  LONG = { name: "Associação Comandante Lisboeta", location: "Vila Nova de Famalicão, Portugal",
           description: "We play together every Thursday night, and on Sundays at the shop by the river. " * 2,
           links: { "website" => "https://example.com", "instagram" => "https://instagram.com/x",
                    "discord" => "https://discord.gg/x", "youtube" => "https://youtube.com/@x",
                    "twitch" => "https://twitch.tv/x", "x" => "https://x.com/x" } }.freeze

  LONG_EVENT = "Weatherlight Games & Collectibles Invitational #2"

  # Every word, link, field and picture past either edge of the screen.
  OUT = <<~JS
    [...document.querySelectorAll("main *, .og *")].filter((el) => {
      if (!el.matches("a, button, input:not([type=hidden]), textarea, img, li") && ![...el.childNodes].some((n) => n.nodeType === 3 && n.data.trim())) return false;
      if (!el.checkVisibility({ checkOpacity: true, checkVisibilityCSS: true }) || el.closest("[aria-hidden=true], .sr-only, dialog")) return false;
      const box = el.getBoundingClientRect();
      return box.width > 1 && (box.right > document.documentElement.clientWidth + 1 || box.left < -1);
    }).map((el) => (el.innerText || el.className || el.tagName).trim().slice(0, 40))
  JS
  # The words under two faces, and the two words of two figures, never touch.
  TOUCHING = <<~JS
    [".te-players b, .te-players small", ".pp-figs span, .pp-figs b"].flatMap((key) => {
      const boxes = [...document.querySelectorAll(key)].map((el) => {
        const range = document.createRange(); range.selectNodeContents(el);
        return { text: el.textContent, box: range.getBoundingClientRect() };
      });
      return boxes.flatMap((a, i) => boxes.slice(i + 1).filter((b) =>
        a.box.left < b.box.right - 0.5 && b.box.left < a.box.right - 0.5 && a.box.top < b.box.bottom - 0.5 && b.box.top < a.box.bottom - 0.5
      ).map((b) => `${a.text} / ${b.text}`));
    })
  JS

  setup do
    @organizer = event_organizers(:standard_organizer)
    names = ["Inês Duarte", "Maximiliano Vasconcelos", "Marta Reis", "Bartolomeu Vaz", "Léo Pinto"]
    @ines, *@others = names.map { |name| community_player(name, elo: 1600) }
    EloRating.update_all(games: 12) # rubocop:disable Rails/SkipsModelValidations
    @team = team_of(@ines, *@others, **LONG)
    history
  end

  teardown { page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride") }

  test "a phone reads the figures, the players, what comes, the results, the commanders" do
    screen(390)
    visit team_path(@team)
    tops = tops_of("h1", "[data-team-description]", "[data-team-link]", "[data-team-figures]", "[data-team-marks]",
                   "[data-team-rank]", "[data-team-players]", "[data-team-next]", "[data-team-results]",
                   "[data-team-commanders]")
    assert_equal tops.sort, tops
    assert_equal 1, tops_of(*(1..5).map { |n| ".te-players li:nth-child(#{n}) .te-face" }).uniq.size, "five in a row"
    assert_equal 1, tops_of(*(1..5).map { |n| ".te-players li:nth-child(#{n}) .te-elo" }).uniq.size, "the Elo level"
  end

  test "a computer has the figures on one line, and the players and commanders at the right" do
    screen(1440)
    visit team_path(@team)
    figures, marks = boxes("[data-team-figures]", "[data-team-marks]")
    assert_operator marks["left"], :>, figures["right"]
    coming, results, players, commanders =
      boxes("[data-team-next]", "[data-team-results]", "[data-team-players]", "[data-team-commanders]")
    assert_equal coming["top"], players["top"]
    assert_operator players["left"], :>, coming["right"]
    assert_equal [coming["left"], players["left"]], [results["left"], commanders["left"]]
    words, line = boxes("[data-team-description]", "[data-team-line]")
    assert_equal [figures["left"], true], [words["left"], words["top"] >= line["bottom"]], "under the name, on its own"
    face, title = boxes(".te-players .te-face", "[data-team-players] h2")
    assert_in_delta title["left"], face["left"], 1.5
  end

  test "nothing passes the screen's edge nor touches, with and without pictures, for a visitor and the captain" do
    each_screen(team_path(@team)) { |where| assert_empty page.evaluate_script(TOUCHING), where }
    attach(@team.logo, "cover1.jpg")
    attach(@team.banner, "cover2.jpg")
    @others.first.user.update!(visibility: "private")
    sign_in_as(@ines.user)
    each_screen(team_path(@team)) { assert_selector "a[data-team-edit]" }
    each_screen(edit_team_path(@team)) { assert_selector "[data-team-editor] [data-account-save] button" }
  end

  test "a small phone keeps common first names on one line, under the title, and the captain's word under theirs" do
    @team.memberships.where.not(user: @ines.user).destroy_all
    %w[Guilherme Alexandre Margarida Constantino].each do |name|
      @team.memberships.create!(user: community_player("#{name} Vaz", elo: 1600).user, status: "accepted")
    end
    EloRating.update_all(games: 12) # rubocop:disable Rails/SkipsModelValidations
    visit team_path(@team)
    [360, 375, 390].each do |width|
      screen(width)
      assert_equal 20, heights(".te-players b").max, "a name in two at #{width} px"
      assert_in_delta boxes("[data-team-players] h2").first["left"], boxes(".te-face").first["left"], 3, "#{width} px"
    end
    screen(320)
    name, captain = boxes(".te-name b", ".te-name small")
    assert_in_delta name["bottom"], captain["top"], 1
    assert_operator words_gap(".te-elo"), :>=, 8, "a space between two Elos"
    page.execute_script("document.querySelector('.te-cmds small').textContent = '12 tournaments'")
    assert_operator heights(".te-cmds small").first, :<, 30, "its tournaments on one line"
  end

  test "the lines that lead on are as tall as a finger needs on a phone" do
    screen(390)
    sign_in_as(@ines.user)
    visit team_path(@team)
    assert_operator heights(".te-rank").sole, :>=, 44
    visit account_path(section: "team")
    ways = heights(".tm-ways a")
    assert_equal [2, true], [ways.size, ways.min >= 44]
  end

  test "a whole line opens its event, a face its player, and Show all the others" do
    screen(390)
    visit team_path(@team)
    assert_selector "[data-team-results] li", count: 5
    fold = find("[data-team-results] summary", text: "Show all 20")
    fold.send_keys(:enter)
    assert_selector "[data-team-results] li", count: 20
    less, last = boxes("[data-team-results] summary", "[data-team-results] details li:last-child")
    assert_operator less["top"], :>=, last["bottom"], "the button ends the open list"
    assert page.evaluate_script("document.activeElement.matches('[data-team-results] summary')")
    fold.assert_text("Show less")
    fold.click
    assert_selector "[data-team-results] li", count: 5
    find("[data-team-results] .te-rows > li", match: :first).click
    assert_current_path(%r{/t/[^/]+/standings})
    visit team_path(@team)
    find("[data-team-next] li", match: :first).click
    assert_current_path play_event_path(Event.find_by!(name: LONG_EVENT).slug), ignore_query: true
  end

  test "the captain sees the chosen pictures before saving, and the page has them after" do
    sign_in_as(@ines.user)
    visit team_path(@team)
    click_on "Edit team"
    choose_picture("logo", "cover1.jpg")
    choose_picture("banner", "cover2.jpg")
    fill_in "Town", with: "Porto"
    click_on "Save team page"
    assert_current_path team_path(@team), ignore_query: true
    assert_text "Team page saved."
    assert_selector "[data-team-line]", text: "Team · Porto"
    assert_selector "img[data-team-logo]"
    assert_selector ".og-cover img", visible: :all
  end

  test "a refused edit stays where it was, says why over the button and keeps what was typed" do
    Team.create!(name: "Porto Combo", owner: users(:player_one))
    screen(390)
    sign_in_as(@ines.user)
    visit edit_team_path(@team)
    fill_in "Name", with: "Porto Combo"
    fill_in "Town", with: "Porto"
    fill_in "Discord", with: "mesa"
    click_on "Save team page"
    assert_selector "[data-account-save] [role=alert] li", count: 2
    assert_selector "[role=alert]", text: "Discord must be a full address"
    assert_field "Name", with: "Porto Combo"
    assert_field "Town", with: "Porto"
    assert_field "Discord", with: "mesa"
    alert = boxes("[role=alert]").first
    assert alert["top"].positive? && alert["bottom"] <= 844, "the reason is on the screen"
    assert_equal LONG[:name], @team.reload.name
  end

  private

  # Twenty results and a cut, a long event to come for everybody, a place in the rankings.
  def history
    (1..4).each do |day|
      event = played([@ines, *@others], on: "2026-12-0#{day}", name: "#{LONG_EVENT} #{day}")
      through_the_cut(event, @ines, *@others)
      event.event_participants.update_all(commander: "Tymna the Weaver / Kraum, Ludevic's Opus") # rubocop:disable Rails/SkipsModelValidations
    end
    RankingContribution.create!(player: @ines, event: Event.find_by!(name: "#{LONG_EVENT} 1"), season: 2026, field: 4,
                                format: "multiplayer", team: @team.name, points: 1862.25)
    coming = open_event(LONG_EVENT, address: "Rua Direita 1, Vila Nova de Famalicão")
    [@ines, *@others].each { |player| coming.event_participants.create!(player: player, accepted_terms: true) }
  end

  def each_screen(path)
    LOCALES.each do |locale|
      visit "#{path}?locale=#{locale}"
      WIDTHS.each do |width|
        screen(width)
        where = "#{width} px (#{locale})"
        assert_empty page.evaluate_script(OUT), "off the screen at #{where}"
        yield where
      end
    end
    visit root_path(locale: "en")
  end

  def choose_picture(kind, file)
    within("[data-picture-preview=#{kind}]") do
      attach_file("team[#{kind}]", file_fixture(file), make_visible: true)
      assert_selector "img[src^='blob:']"
    end
  end

  def attach(slot, file)
    slot.attach(io: file_fixture(file).open, filename: file, content_type: "image/jpeg")
  end

  def heights(key)
    page.evaluate_script("[...document.querySelectorAll(arguments[0])].map((el) => Math.round(el.offsetHeight))", key)
  end

  # The least space between the words of two neighbours.
  def words_gap(key)
    page.evaluate_script(<<~JS, key)
      Math.min(...[...document.querySelectorAll(arguments[0])].map((el) => {
        const range = document.createRange(); range.selectNodeContents(el); return range.getBoundingClientRect();
      }).flatMap((box, i, all) => i ? [box.left - all[i - 1].right] : []))
    JS
  end

  def tops_of(*keys) = boxes(*keys).pluck("top")

  def boxes(*keys)
    page.evaluate_script(<<~JS, keys)
      arguments[0].map((key) => {
        const box = document.querySelector(key).getBoundingClientRect();
        return { top: Math.round(box.top), bottom: box.bottom, left: Math.round(box.left), right: box.right };
      })
    JS
  end

  def screen(width)
    phone = width < 700
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride",
                                    width: width, height: phone ? 844 : 900, deviceScaleFactor: 1, mobile: phone)
  end
end
