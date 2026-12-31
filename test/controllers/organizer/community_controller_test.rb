# frozen_string_literal: true

require "test_helper"

module Organizer
  # Organizer mode → Community: who may open it, its head and its five tabs.
  class CommunityControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
    include CommunityWorld
    include Collaborators
    include MetagameWorld

    setup do
      travel_to Time.zone.local(2026, 12, 31, 12)
      @organizer = other_organizer
      @me = @organizer.user
      @rita = community_player("Rita Sarmento", country: "PT", elo: 1648, visibility: "public", handle: "rita")
      @marek = community_player("Marek Nowicki", country: "PL", elo: 1702, visibility: "public", handle: "marek")
      @hidden = community_player("Hidden Person", country: "FR", elo: 1999, visibility: "private", handle: "hidden")
      sign_in(@me)
    end

    teardown { Features.settings = nil }

    def sign_in(user)
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end

    def names = css_select("tr[data-community-player] [data-community-name]").map { |name| name.text.squish }
    def row(player) = "tr[data-community-player='#{player.id}']"

    test "organizers only: signed out, a judge and a suspended organizer are sent away" do
      delete session_path
      get organizer_community_path
      assert_redirected_to new_session_path

      judge = community_player("Judge").user
      EventStaff.create!(event: open_event, user: judge, role: "judge")
      sign_in(judge)
      get organizer_community_path
      assert_redirected_to organizer_root_url

      @organizer.update!(suspended_at: Time.current)
      sign_in(@me)
      get organizer_community_path
      assert_response :redirect
    end

    test "with the module off the addresses answer 404 and the menu has no line" do
      Features.settings = Features::NAMES.index_with(true).merge(community: false)
      get organizer_community_path
      assert_response :not_found
      post organizer_community_messages_path
      assert_response :not_found
      get organizer_root_path
      assert_select "[data-sidebar-line=community]", 0
    end

    test "its line in the menu stands right under the organizer, above Dashboard" do
      get organizer_community_path

      assert_response :success
      assert_select "[data-sidebar-organizer] + [data-sidebar-line=community][aria-current=page] + " \
                    "[data-sidebar-line=dashboard]:not([aria-current])", 1
    end

    test "before a tournament ends: the title and one note, no tabs" do
      get organizer_community_path

      assert_select "h1", text: "Community"
      assert_select "[data-empty-note]", text: "Players appear here once one of your tournaments ends."
      assert_select "[data-community-tabs], table", 0
    end

    test "with only players added by name it says how many there are" do
      played(%w[Ana Rui])
      get organizer_community_path

      assert_select "[data-empty-note]", text: "Players with an account appear here."
      assert_select "[data-community-guests]", text: /\A2 entries were added by name/
      assert_select "[data-community-tabs]", 0
    end

    test "the head on every tab: the line, the figures and the countries with most players" do
      played([@rita, @marek, @hidden])
      played([@rita], on: "2026-10-02")

      %w[players champions metagame statistics].each do |tab|
        get organizer_community_path(tab: tab)
        assert_response :success
        assert_select "[data-community-line]", text: "3 players from 2 countries have played your tournaments."
        assert_equal %w[1 3 1675], css_select("[data-community-figure] b").map(&:text), tab
        assert_equal ["Poland 50%", "Portugal 50%"],
                     css_select("[data-community-country]").map { |line| line.text.squish.sub(/\A\S+ /, "") }.sort
      end
    end

    test "one player from one country reads in the singular, none without countries" do
      played([@rita])
      get organizer_community_path
      assert_select "[data-community-line]", text: "1 player from 1 country has played your tournaments."

      @rita.user.update!(country: nil)
      get organizer_community_path
      assert_select "[data-community-line]", text: "1 player has played your tournaments."
    end

    test "the tabs with how many each has; an unknown one is Players; Euro only with a qualifier" do
      event = played([@rita, @marek])
      get organizer_community_path(tab: "euro")
      assert_equal %w[players champions metagame statistics],
                   css_select("[data-community-tab]").pluck("data-community-tab")
      assert_select "[data-community-tab=players][aria-current=page]", text: /Players.*2/m
      assert_select "[data-community-tab=champions]", text: /Champions.*1/m
      assert_select "th[data-sort=euro]", 0

      event.update_columns(road_ticket_count: 2) # rubocop:disable Rails/SkipsModelValidations
      get organizer_community_path(tab: "euro")
      assert_select "[data-community-tab=euro][aria-current=page]", text: /Euro tickets.*2/m
      get organizer_community_path
      assert_select "th[data-sort=euro]", 1
    end

    test "a row says who, from where, how often, how strong, the last one and the best" do
      event = played([@marek, @rita], name: "Porto Winter Open")
      played([@rita, "Guest", "Other"], on: "2026-10-02", name: "Braga Day")

      get organizer_community_path
      assert_equal ["Rita Sarmento", "Marek Nowicki"], names
      assert_select row(@rita) do
        assert_select "[data-col=country]", text: /Portugal/
        assert_select "[data-col=regularity]", text: "Returning"
        assert_select "[data-col=elo]", text: "1648"
        assert_select "[data-col=tournaments] b", text: "2"
        assert_select "[data-col=last]", text: "28 Dec 2026"
        assert_select "[data-col=best] b", text: "1st of 3"
        assert_select "[data-col=best] a", text: "Braga Day"
      end
      assert_select "#{row(@marek)} [data-col=best] a[href=?]", play_event_path(event.slug)
      assert_select "[data-community-guests]", text: /\A2 entries/
    end

    test "a private profile keeps its country, Elo, picture and link to itself, on every tab" do
      played([@hidden, @rita])
      @hidden.user.avatar.attach(io: file_fixture("cover1.jpg").open, filename: "a.jpg")
      @rita.user.avatar.attach(io: file_fixture("cover1.jpg").open, filename: "a.jpg")

      get organizer_community_path
      assert_select row(@hidden) do
        assert_select "[data-col=country]", text: "–"
        assert_select "[data-col=elo]", text: "–"
        assert_select "img", 0
        assert_select "[data-community-profile]", 0
      end
      assert_select "#{row(@rita)} td img", minimum: 1
      assert_select "#{row(@rita)} a[data-community-profile][href=?]", profile_path("rita")
      assert_select "select[name=country] option[value=FR]", 0

      %w[players champions metagame statistics].each do |tab|
        get organizer_community_path(tab: tab)
        seen = css_select("main").text + css_select("main a").pluck("href").join(" ")
        assert_no_match(%r{1999|France|/p/hidden}, seen)
      end
    end

    test "nobody's e-mail is on the page" do
      played([@rita, @hidden])
      open_event
      %w[players champions metagame statistics].each do |tab|
        get organizer_community_path(tab: tab)
        assert_no_match(/#{Regexp.escape(@rita.user.email_address)}|#{Regexp.escape(@hidden.user.email_address)}/, body)
      end
    end

    test "search, filters and order, kept by the bar and the column heads" do
      played([@rita, @marek])
      played([@rita], on: "2026-10-02")

      get organizer_community_path(q: "nowi")
      assert_equal ["Marek Nowicki"], names
      get organizer_community_path(country: "PT", sort: "elo")
      assert_equal ["Rita Sarmento"], names
      assert_select "form[data-filter-bar] select[name=country] option[selected][value=PT]"
      assert_select "form[data-filter-bar] input[type=hidden][name=sort][value=elo]"
      get organizer_community_path(regularity: "first")
      assert_equal ["Marek Nowicki"], names
      get organizer_community_path(sort: "elo", q: "a")
      assert_equal ["Marek Nowicki", "Rita Sarmento"], names
      assert_select "th[data-sort=elo][aria-sort=descending] a[href*='dir=asc'][href*='q=a']"
      assert_select "th[data-sort=player][aria-sort=none] a[href*='sort=player']"
    end

    test "nobody matching says so; odd parameters change nothing" do
      played([@rita])
      get organizer_community_path(q: "zzz")
      assert_select "[data-empty-note]", text: "No player matches."

      get organizer_community_path(q: ["x"], country: "XX", sort: "email", dir: "up", page: "-3", host: "evil.example")
      assert_response :success
      assert_equal ["Rita Sarmento"], names
      assert_no_match(/evil\.example/, css_select("th a").pluck("href").join)
    end

    test "25 a page with the site's pager, and every match at hand for Select all" do
      players = Array.new(27) { |i| community_player("Player #{format('%02d', i)}") }
      played(players)

      get organizer_community_path(sort: "player")
      assert_equal 25, names.size
      assert_select "[data-standings-pages] nav.pagination a[rel=next][href*='sort=player']"
      assert_select "[data-community-target=offer] button", text: "Select all 27"
      all = css_select("[data-community-all-value]").first["data-community-all-value"]
      assert_equal players.map(&:id).sort, JSON.parse(all).sort

      get organizer_community_path(sort: "player", page: 2)
      assert_equal ["Player 25", "Player 26"], names
    end

    test "each row has a box to choose it and a menu that says where the player stands in each event" do
      played([@rita, @marek])
      invited = open_event("Porto Masters", invitation_only: true)
      open = open_event("Lisboa Open", start_time: 40.days.from_now, end_time: 41.days.from_now)
      EventInvitation.create!(event: invited, user: @rita.user, invited_by: @me)
      entry(open, @marek)

      get organizer_community_path
      assert_select "#{row(@rita)} input[type=checkbox][value=?]", @rita.id
      assert_select "#{row(@rita)} [data-community-menu]" do
        assert_select "form[data-turbo-frame=modal][action=?]", window_organizer_community_invitations_path
        assert_select "input[type=hidden][name=players][value=?]", @rita.id
        assert_select "button[formaction=?]", window_organizer_community_messages_path
        assert_select "[data-community-event='#{invited.id}']", text: /Porto Masters.*by invitation.*Invited/m
        assert_select "button[name=event_id][value='#{invited.id}']", 0
        assert_select "button[name=event_id][value='#{open.id}']", text: /Lisboa Open/
      end
      assert_select "#{row(@marek)} [data-community-event='#{open.id}'] [data-community-answer]", text: "Registered"
    end

    test "with no event open the menu says so and links to a new tournament" do
      played([@rita])
      get organizer_community_path
      assert_select "#{row(@rita)} [data-community-no-events] a[href=?]", new_organizer_tournament_path
    end

    test "Champions: most wins first; a winner without an account has no box and no menu" do
      played([@rita, @marek], name: "Porto Winter Open")
      played([@rita], on: "2026-10-02", name: "Aveiro Sunday")
      played(["Guest", @marek], on: "2026-11-02", name: "Faro Cup")

      get organizer_community_path(tab: "champions")
      rows = css_select("tr[data-community-champion]")
      said = rows.map { |line| line.css("[data-community-name], [data-col=wins] b").map(&:text) }
      assert_equal [["Rita Sarmento", "2"], %w[Guest 1]], said
      assert_equal ["Porto Winter Open", "Aveiro Sunday"], rows.first.css("[data-col=won] a").map(&:text)
      assert_equal 1, rows.first.css("input[type=checkbox]").size
      assert_empty rows.last.css("input[type=checkbox], [data-community-menu]")
    end

    test "who the staff added by typing an e-mail did not register" do
      event = open_event("Shop night")
      @rita.user.update!(email_address: "rita@example.com")
      [[@rita.user.email_address, ""], ["new@example.com", "New Person"]].each do |email, name|
        entry = { player_email: email, player_name: name, accepted_terms: "1" }
        post organizer_tournament_event_participants_path(event), params: { mode: "email", event_participant: entry }
      end
      assert_equal 2, event.event_participants.count
      event.update_columns(state: "finished", start_time: 1.hour.from_now) # rubocop:disable Rails/SkipsModelValidations

      get organizer_community_path(tab: "statistics")
      assert_select "[data-community-strip=often]", 1
      assert_select "[data-community-strip=registration]", 0
      assert event.event_participants.all?(&:reporting_email), "their e-mail still goes in the exports"
    end

    test "tournaments finished without places leave Champions with a note" do
      event = played([@rita])
      event.event_participants.update_all(final_position: nil) # rubocop:disable Rails/SkipsModelValidations
      get organizer_community_path(tab: "champions")
      assert_select "[data-empty-note]", 1
      get organizer_community_path
      assert_select "#{row(@rita)} [data-col=best]", text: "–"
    end

    test "Euro tickets: those to choose lead to the holders card, the others say who chose" do
      event = played([@rita, @marek], road_ticket_count: 2, road_due_at: 4.days.from_now, name: "Porto Winter Open")
      holder = event.event_participants.find_by!(player: @rita)
      event.road_tickets.create!(number: 1, event_participant: holder, given_by: @me)

      get organizer_community_path(tab: "euro")
      assert_select "[data-community-euro]", text: "1 winner set, 1 to choose"
      assert_select "tr[data-community-ticket]", 2
      assert_select "a[data-community-choose][href=?]", edit_organizer_tournament_path(event, anchor: "road-tickets")
      assert_select "tr[data-community-ticket] [data-col=chosen]", text: "4 days left to choose"
      assert_select "tr[data-community-ticket] [data-col=chosen]", text: "You"
    end

    test "Euro tickets of another's event organized together: not chosen yet, no button" do
      event = played([@rita], organizer: event_organizers(:standard_organizer), road_ticket_count: 1)
      EventCollaboration.create!(event: event, event_organizer: @organizer, state: "accepted")

      get organizer_community_path(tab: "euro")
      assert_select "a[data-community-choose]", 0
      assert_select "[data-col=winner]", text: "Not chosen yet"
    end

    test "Metagame: only their tournaments, three with art, the table and the champions" do
      clear_finished_tournaments
      decks = ["Kraum / Tymna", "Kraum / Tymna", "Kraum / Tymna", "Najeela", "Najeela", "Winota", "Etali", "Magda"]
      mine = finished_tournament(at: Time.zone.local(2026, 11, 7, 10), country: "PT", name: "Mine", commanders: decks)
      mine.update_columns(event_organizer_id: @organizer.id) # rubocop:disable Rails/SkipsModelValidations
      finished_tournament(at: Time.zone.local(2026, 11, 8, 10), country: "PT", name: "Theirs",
                          commanders: ["Yuriko"] * 8)

      get organizer_community_path(tab: "metagame")
      assert_response :success
      assert_select "[data-community-decks]", text: "8 decks and 5 commanders in 1 tournament."
      assert_select "[data-community-podium] li", 3
      assert_select "tr[data-community-commander]", 5
      assert_select "[data-community-meta-champion]", 1
      assert_select "select[name=period] option[selected][value='2026']"
      assert_no_match(/Yuriko/, css_select("main").text)
    end

    test "Metagame with nothing played is one note, also with the site's Metagame page off" do
      Features.settings = Features::NAMES.index_with(true).merge(metagame: false)
      played([@rita])
      get organizer_community_path(tab: "metagame")
      assert_select "[data-empty-note]", 1
      assert_select "[data-community-podium]", 0
    end

    test "Statistics: the months in squares and the groups, which add up to the players" do
      played([@rita, @marek, @hidden])
      played([@rita], on: "2026-02-02")

      get organizer_community_path(tab: "statistics")
      assert_select "[data-community-months] li", 6
      assert_select "[data-community-months] li:last-child strong", text: "3"
      assert_select "[data-community-part]", minimum: 3
      often = css_select("[data-community-strip=often] [data-community-part] b").sum { |part| part.text.to_i }
      assert_equal 3, often
      assert_equal ["Marek Nowicki", "Rita Sarmento"], css_select("[data-community-highest] li b").map(&:text)

      get organizer_community_path(tab: "statistics", months: "24")
      assert_select "[data-community-months] li", 24
      get organizer_community_path(tab: "statistics", months: "7")
      assert_select "[data-community-months] li", 6
    end

    test "Statistics without anybody rated or from anywhere leaves those sections out" do
      played([community_player("Nobody")])
      get organizer_community_path(tab: "statistics")
      assert_response :success
      assert_select "[data-community-strip=elo], [data-community-highest], [data-community-countries]", 0
    end

    test "the three languages have every text" do
      event = played([@rita, @marek, "Guest"], road_ticket_count: 2, road_due_at: 2.days.from_now)
      event.road_tickets.create!(number: 1, event_participant: event.event_participants.find_by!(player: @rita))
      open_event
      %w[en pt es].product(%w[players champions euro metagame statistics]).each do |locale, tab|
        get organizer_community_path(locale: locale, tab: tab)
        assert_response :success
        assert_no_match(/translation[ _]missing/i, body, "#{locale} #{tab}")
      end
    end

    test "the page asks as many questions for thirty players as for three" do
      open_event
      played([@rita, @marek, @hidden])
      few = queries { get organizer_community_path }
      played(Array.new(30) { |i| community_player("P#{i}", country: "PT", visibility: "public", handle: "p-#{i}") })
      many = queries { get organizer_community_path }
      assert_operator many, :<=, few + 2
    end

    private

    def queries(&block)
      count = 0
      counter = ->(*, payload) { count += 1 unless payload[:cached] || payload[:name] == "SCHEMA" }
      ActiveSupport::Notifications.subscribed(counter, "sql.active_record", &block)
      count
    end
  end
end
