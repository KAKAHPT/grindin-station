# frozen_string_literal: true

require "test_helper"

# /road-to-euro (2026-12-16): the public page of the qualifiers, their tickets and the qualified players.
class RoadControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength -- one page, all its parts
  setup { travel_to Time.zone.local(2026, 12, 16, 12, 0) }
  teardown { Features.settings = nil }

  test "a visitor sees the head, the figures and the qualifiers to come" do
    soon = qualifier(:registration_open, days: 3, tickets: 2)
    get road_path

    assert_response :success
    assert_select "[data-road-head] h1", text: "Road to the cEDH European Championship"
    assert_select "[data-road-head] [data-road-logo] img[width='140']", 1
    assert_select "[data-road-figure]", 4
    assert_select "[data-road-events=upcoming] li[data-road-event='#{soon.id}']", 1 do
      assert_select "a[href=?]", play_event_path(soon.slug), text: soon.name
      assert_select "[data-road-tickets] img[width='22']", 1
      assert_select "[data-road-tickets] [aria-hidden]", text: "×2"
      assert_select "[data-road-tickets]", text: /2 tickets/
      assert_select "time[datetime='2026-12-19']", text: "19 Dec"
    end
    assert_select "[data-road-champions]", 1
    assert_select "button[data-road-take-off]", 0
  end

  # Each number once. The switch is the lists' title and has both counts, whichever is open.
  test "the switch says how many are upcoming and played, and no figure or heading says it again" do
    2.times { |i| qualifier(:registration_open, days: 3 + i) }
    qualifier(:finished, days: -1)

    { {} => "Upcoming 2", { show: "played" } => "Played 1", { country: "ES" } => "Upcoming 0" }.each do |params, open|
      get road_path(**params)
      others = params[:country] ? ["Upcoming 0", "Played 0"] : ["Upcoming 2", "Played 1"]
      assert_equal(others, css_select("[data-road-show] a").map { |link| link.text.squish })
      assert_select "[data-road-show] a.on[aria-current=page]", text: /#{open}/
      assert_select "[data-road-events] h2.sr-only", 1
    end
    assert_select "[data-road-figure=tickets] i", 0
    assert_select "[data-road-figure] i", 2

    get road_path(tab: "qualified")
    assert_select "[data-road-qualified] h2.sr-only", text: "Qualified"
    assert_select "[data-road-qualified] .rd-h", 0
  end

  test "beside the events, the championship's own site and Discord instead of How it works" do
    qualifier(:registration_open, days: 3, tickets: 2)
    get road_path

    assert_select "[data-road-how]", 0
    assert_no_match(/How it works/, response.body)
    assert_select "[data-road-more]", 1 do
      assert_select "a[data-road-site][href='https://www.cedheurope.com/'][target=_blank][rel~=noopener]",
                    text: /cedheurope\.com/
      assert_select "a[data-road-discord][href='https://discord.gg/sjkjRVrYu4'][target=_blank][rel~=noopener]",
                    text: /Discord/
    end
  end

  # Lines, no boxes and no banners behind the tournaments.
  test "the page has no boxes and no banner behind a tournament" do
    qualifier(:registration_open, days: 3, tickets: 2)
    get road_path
    assert_select "[data-road-page] .eu-card", 0
    assert_select "[data-road-event][style]", 0

    get road_path(tab: "qualified")
    assert_select "[data-road-page] .eu-card", 0
  end

  # The name and, under it, the commander they played; the place is on the Qualified tab.
  test "latest qualified shows the name and the commanders, never the place" do
    event = qualifier(:finished, days: -1, tickets: 2)
    first, second = event.event_participants.where(final_position: [1, 2]).order(:final_position).to_a
    first.update_columns(commander: "Tymna the Weaver / Kraum, Ludevic's Opus") # rubocop:disable Rails/SkipsModelValidations
    second.update_columns(commander: nil, decklist: nil) # rubocop:disable Rails/SkipsModelValidations
    [first, second].each_with_index { |entry, i| event.road_tickets.create!(event_participant: entry, number: i + 1) }

    get road_path
    assert_select "[data-road-latest] li", 2
    assert_select "[data-road-latest] li", text: /#{first.player.name}\s+Kraum, Ludevic's Opus \+ Tymna the Weaver/
    assert_select "[data-road-latest] small", 1
    assert_select "[data-road-latest] .rd-place", 0
    assert_operator response.body.index("data-road-latest"), :<, response.body.index("data-road-champions")
  end

  # The win percentage and the number of wins in place of the bar.
  test "champion commanders show the part of the qualifiers they won and the wins" do
    names = ["Kinnan, Bonder Prodigy", "Kinnan, Bonder Prodigy", "Najeela, the Blade-Blossom"]
    names.each_with_index do |name, i|
      qualifier(:finished, days: -1 - i).event_participants.find_by(final_position: 1).update_columns(commander: name) # rubocop:disable Rails/SkipsModelValidations
    end

    get road_path
    rows = css_select("[data-road-champions] li").map { |row| row.text.squish }
    assert_equal ["Kinnan, Bonder Prodigy 67% / 2 wins", "Najeela, the Blade-Blossom 33% / 1 win"], rows
    assert_select "[data-road-champions] li i", 0
  end

  test "played rows: the winner and their commanders, the tickets still to give and the Metagame link" do
    event = qualifier(:finished, days: -1, tickets: 2)
    winner = event.event_participants.find_by(final_position: 1)
    winner.update_columns(commander: "Tymna the Weaver / Kraum, Ludevic's Opus") # rubocop:disable Rails/SkipsModelValidations
    event.road_tickets.create!(event_participant: winner, number: 1)

    get road_path(show: "played")
    assert_select "[data-road-events=played] li[data-road-event='#{event.id}']", 1 do
      assert_select "[data-road-winner]", text: /Won by #{winner.player.name}/
      assert_select "[data-road-winner]", text: /Kraum, Ludevic's Opus \+ Tymna the Weaver/
      assert_select "[data-road-left]", text: /1 still to give/
      assert_select "a[data-road-metagame][href=?]", play_metagame_path(event.slug)
    end
  end

  test "a winner with no commander shows Won by alone; a past unfinished one shows no winner" do
    plain = qualifier(:finished, days: -1)
    past = qualifier(:registration_closed, days: -2)

    get road_path(show: "played")
    assert_select "li[data-road-event='#{plain.id}'] [data-road-winner]", text: /Won by/
    assert_select "li[data-road-event='#{plain.id}'] [data-road-winner] small", 0
    assert_select "li[data-road-event='#{past.id}'] [data-road-winner]", 0
    assert_select "li[data-road-event='#{past.id}'] a[data-road-metagame]", 0
  end

  test "the Qualified tab lists the holders, the @handle only for a public profile, and filters by country" do
    event = qualifier(:finished, days: -1, tickets: 2)
    shown, hidden = event.event_participants.where(final_position: [1, 2]).order(:final_position).to_a
    shown.player.user.update!(handle: "road-shown", visibility: "public", country: "PT")
    hidden.player.user.update!(handle: "road-hidden", visibility: "private", country: "ES")
    event.road_tickets.create!(event_participant: shown, number: 1)
    event.road_tickets.create!(event_participant: hidden, number: 2)

    get road_path(tab: "qualified")
    assert_select "[data-road-qualified] tbody tr", 2
    assert_select "[data-road-qualified] a[href=?]", profile_path("road-shown")
    assert_select "[data-road-qualified] a[href=?]", profile_path("road-hidden"), 0
    assert_includes response.body, hidden.player.name

    get road_path(tab: "qualified", country: "ES")
    assert_select "[data-road-qualified] tbody tr", 1
    assert_select "[data-road-qualified] tbody tr", text: /#{hidden.player.name}/
  end

  test "a page number that is not one, or past the end, still lists the qualified players" do
    event = qualifier(:finished, days: -1, tickets: 1)
    event.road_tickets.create!(event_participant: event.event_participants.find_by(final_position: 1), number: 1)

    get "#{road_path(tab: 'qualified')}&page[]=x"
    assert_response :success
    assert_select "[data-road-qualified] tbody tr", 1

    get road_path(tab: "qualified", page: 99)
    assert_select "[data-road-qualified] tbody tr", 1
    assert_select "[data-road-qualified] .rd-none", 0
  end

  test "Take off keeps the list the admin was on" do
    kept = qualifier(:finished, days: -1)
    post session_path, params: { session: { email_address: users(:admin_user).email_address, password: "password123" } }
    get road_path(show: "played", country: "pt")
    assert_select "li[data-road-event='#{kept.id}'] form[action=?]",
                  admin_road_event_path(kept, to: "out", show: "played", country: "PT")
  end

  test "a site admin sees Take off the Road on each row and the Taken off list" do
    kept = qualifier(:registration_open, days: 3)
    off = qualifier(:registration_open, days: 4)
    off.update_columns(road_excluded: true) # rubocop:disable Rails/SkipsModelValidations
    post session_path, params: { session: { email_address: users(:admin_user).email_address, password: "password123" } }

    get road_path
    assert_select "li[data-road-event='#{kept.id}'] form[action=?] button[data-road-take-off]",
                  admin_road_event_path(kept, to: "out")
    assert_select "[data-road-excluded] li[data-road-excluded-event='#{off.id}'] form[action=?]",
                  admin_road_event_path(off, to: "in")
  end

  test "module off: 404 and no sitemap line; on: in the sitemap" do
    get "/sitemap.xml"
    assert_includes response.body, "/road-to-euro</loc>"

    Features.settings = Features.launch
    Rails.cache.clear
    get "/road-to-euro"
    assert_response :not_found
    get "/sitemap.xml"
    assert_not_includes response.body, "/road-to-euro</loc>"
  end

  test "the page reads in every language" do
    qualifier(:finished, days: -1)
    %w[en pt es].each do |locale|
      get road_path(locale: locale, show: "played")
      assert_response :success
      assert_not_includes response.body, "translation missing"
      get road_path(locale: locale, tab: "qualified")
      assert_not_includes response.body, "translation missing"
    end
  end

  private

  def qualifier(state, days:, tickets: 1)
    event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: state)
    start = days.days.from_now
    event.update_columns(road_ticket_count: tickets, start_time: start, end_time: start + 8.hours, country: "PT") # rubocop:disable Rails/SkipsModelValidations
    if state == :finished
      event.event_participants.order(:id).each_with_index do |entry, i|
        entry.update_column(:final_position, i + 1) # rubocop:disable Rails/SkipsModelValidations
      end
    end
    event.reload
  end
end
