# frozen_string_literal: true

require "test_helper"
require_relative "../support/team_world"

# /teams/:slug, open to everybody, and its editor, for the captain and site admins.
class TeamPublicPageTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength -- one test per case
  include TeamWorld

  setup do
    @organizer = event_organizers(:standard_organizer)
    @ines = community_player("Inês Duarte")
    @rui = community_player("Rui Tavares")
    @team = team_of(@ines, @rui, location: "Lisboa", description: "Every Thursday.",
                                 links: { "discord" => "https://discord.gg/mesa" })
  end

  teardown { Features.settings = nil }

  test "anybody opens the page: who they are, the figures and each section there is" do
    event = played([@rui, @ines, "a"])
    event.event_participants.find_by!(player: @rui).update!(commander: "Kinnan")
    open_event("Lisboa Open").event_participants.create!(player: @ines, accepted_terms: true)

    get team_path(@team)

    assert_response :success
    assert_select "title", text: /Mesa Quatro/
    assert_select "h1", text: "Mesa Quatro"
    assert_select "[data-team-line]", text: "Team · Lisboa"
    assert_select "[data-team-description]", text: "Every Thursday."
    assert_select "a[data-team-link=discord][href='https://discord.gg/mesa']"
    assert_select "[data-figure=tournaments] b", text: "1"
    assert_select "[data-figure=conversion]"
    assert_select "[data-mark]", 1
    assert_select "[data-team-players] li", 2
    assert_select "[data-team-players] a[href=?][aria-label='Inês Duarte']", profile_path(@ines.user.handle),
                  text: "Inês"
    assert_select "[data-team-next] li", text: /Lisboa Open/
    assert_select "[data-team-results] li", text: /Rui Tavares.*3 players.*1st/m
    assert_select "[data-team-results] a[href=?]", play_standings_path(event.slug), 2
    assert_select "[data-team-commanders] li", text: /Kinnan/
    assert_select "meta[name=robots]", 0
    assert_select "[data-team-edit]", 0
  end

  test "every language draws it" do
    played([@ines])
    %w[pt es].each do |locale|
      get team_path(@team, locale: locale)
      assert_response :success
      assert_select "[data-team-results]", text: /1\.º/
    end
  end

  test "a hidden player is not named to who is outside the team" do
    @rui.user.update!(visibility: "private")
    played([@rui, @ines])
    get team_path(@team)
    assert_select "[data-team-players] li", text: "Private profile"
    assert_not_includes response.body, "Rui Tavares"
    assert_not_includes response.body, @rui.user.handle
    sign_in(@ines.user)
    get team_path(@team)
    assert_select "[data-team-players] li a", 1 # named to the team, with no profile that would open
    assert_select "[data-team-players] li b", text: "Rui"
  end

  test "five lines in sight, the others behind Show all" do
    6.times { |day| played([@rui], on: "2026-12-0#{day + 1}") }
    get team_path(@team)
    assert_select "[data-team-results] > ul > li", 5
    assert_select "[data-team-results] details[data-team-more] li", 1
    assert_select "[data-team-results] summary", text: /Show all 6/
  end

  test "with older results left out the fold does not say all" do
    21.times { |day| played([@rui], on: "2026-11-#{format('%02d', day + 1)}") }
    get team_path(@team)
    assert_select "[data-team-results] details[data-team-more] li", 15
    assert_select "[data-team-results] summary", text: /Show 15 more/
  end

  test "the day of a result has its year once it is almost one ago" do
    travel_to Time.zone.local(2027, 1, 2) do
      played([@rui], on: "2026-12-13")
      played([@rui], on: "2026-01-20")
      get team_path(@team)
      assert_select "[data-team-results] li:first-child small", text: /· 13 Dec\z/
      assert_select "[data-team-results] li:last-child small", text: /· 20 Jan 2026\z/
    end
  end

  test "an event being played says so; one without a date says TBA" do
    event = open_event("Lisboa Open")
    event.event_participants.create!(player: @ines, accepted_terms: true)
    event.update_columns(state: "swiss", address: "Rua Augusta 1, Lisboa") # rubocop:disable Rails/SkipsModelValidations
    get team_path(@team)
    assert_select "[data-team-next] li small", text: "Playing now · Lisboa"
    assert_select "[data-team-next] li [aria-label='Inês Duarte']"
    event.update_columns(state: "registration_open", date_tba: true) # rubocop:disable Rails/SkipsModelValidations
    get team_path(@team)
    assert_select "[data-team-next] li", text: /TBA/
  end

  test "its place leads to that season of the Teams Rank" do
    RankingContribution.create!(player: @rui, event: played([@rui]), season: 2026, format: "multiplayer", field: 4,
                                team: @team.name, points: 1)
    get team_path(@team)
    assert_select "a[data-team-rank][href=?]", rankings_path(tab: "teams", season: 2026),
                  text: "1st in Teams Rank 2026 · 1 point"
  end

  test "points of a league alone: its place, and no word of an empty team" do
    league = LeagueBuilder.build(players: 0, organizer: @organizer, state: :finished)
    entry(league, @rui, final_position: 1)
    RankingContribution.create!(player: @rui, event: league, season: 2026, format: "multiplayer", field: 4,
                                team: @team.name, points: 30)
    get team_path(@team)
    assert_select "a[data-team-rank]", text: "1st in Teams Rank 2026 · 30 points"
    assert_select "[data-team-figures], [data-team-marks], [data-empty-note], meta[name=robots]", 0
  end

  test "what the captain wrote stays text in the page's head" do
    text = %("><meta http-equiv="refresh" content="0;url=https://example.com"> & "us")
    [{ description: text }, { description: nil, location: text }].each do |written|
      @team.update!(written)
      get team_path(@team)
      assert_select "meta[http-equiv=refresh]", 0
      assert_includes css_select("meta[property='og:description']").sole["content"], text
    end
  end

  test "a shared link shows the banner, or else the logo, and the sentence" do
    get team_path(@team)
    assert_select "meta[property='og:description'][content='Every Thursday.']"
    assert_select "meta[property='og:image'][content*='og.jpg']"
    @team.logo.attach(io: file_fixture("cover1.jpg").open, filename: "logo.jpg", content_type: "image/jpeg")
    @team.update!(description: nil)
    get team_path(@team)
    assert_select "meta[property='og:description'][content='Team · Lisboa']"
    assert_select "meta[property='og:image'][content*='logo']"
    @team.banner.attach(io: file_fixture("cover2.jpg").open, filename: "banner.jpg", content_type: "image/jpeg")
    get team_path(@team)
    assert_select "meta[property='og:image'][content*='banner']"
  end

  test "a team with nothing to tell says so and asks not to be listed" do
    get team_path(@team)
    assert_select "[data-empty-note]", text: "No tournaments yet."
    assert_select "meta[name=robots][content=noindex]"
    assert_select "[data-team-figures], [data-team-next], [data-team-results], [data-team-commanders]", 0
  end

  test "players who all keep their results private: one line, no figures" do
    played([@ines])
    @team.members.each { |user| user.update!(show_results: false) }
    get team_path(@team)
    assert_select "[data-team-results-private]"
    assert_select "[data-team-figures], [data-team-results], [data-empty-note]", 0
  end

  test "no such team, one that ended and the module off are not found" do
    get team_path("nobody")
    assert_response :not_found
    Features.settings = Features.settings.merge(teams: false)
    get "/teams/mesa-quatro"
    assert_response :not_found
    Features.settings = nil
    @team.destroy!
    get "/teams/mesa-quatro"
    assert_response :not_found
  end

  # Who edits

  test "a visitor signs in first; a player of the team who is not its captain finds no editor" do
    get edit_team_path(@team)
    assert_redirected_to new_session_path
    change(name: "Mine")
    assert_redirected_to new_session_path

    [@rui.user, community_player("Somebody").user].each do |user|
      sign_in(user)
      get edit_team_path(@team)
      assert_response :not_found
      change(name: "Mine")
      assert_response :not_found
      get team_path(@team)
      assert_select "[data-team-edit]", 0
    end
    assert_equal "Mesa Quatro", @team.reload.name
  end

  test "the captain edits everything, under the same address, and it is written down" do
    sign_in(@ines.user)
    get team_path(@team)
    assert_select "a[data-team-edit][href=?]", edit_team_path(@team)
    get edit_team_path(@team)
    assert_select "form[action=?][enctype='multipart/form-data']", team_path(@team)
    assert_select "input[name='team[links][discord]'][value='https://discord.gg/mesa']"

    change(name: "Lisbon Lords", location: "Porto", description: "New.", links: { website: "mesa.pt", discord: "" },
           logo: picture("cover1.jpg"), banner: picture("cover2.jpg"))

    assert_redirected_to "/teams/mesa-quatro"
    assert_equal "Team page saved.", flash[:bell_notice]
    @team.reload
    assert_equal ["Lisbon Lords", "Porto", "New.", { "website" => "https://mesa.pt" }],
                 [@team.name, @team.location, @team.description, @team.links]
    assert @team.logo.attached? && @team.banner.attached?
    assert_equal(["Lisbon Lords"] * 2, [@ines, @rui].map { |player| player.user.reload.team })
    line = AuditEvent.for_action("team_page_changed").sole
    assert_equal [@ines.user, @team], [line.actor_user, line.subject]
    assert_equal %w[banner description links location logo name], line.data["changed"].sort
  end

  test "a picture left empty stays, and a save that changes nothing is not written down" do
    @team.logo.attach(io: file_fixture("cover1.jpg").open, filename: "logo.jpg", content_type: "image/jpeg")
    sign_in(@ines.user)
    change(name: "Mesa Quatro", logo: "", banner: "not a file")
    assert_redirected_to team_path(@team)
    assert @team.reload.logo.attached?
    assert_empty AuditEvent.for_action("team_page_changed")
  end

  test "a refused save says why and keeps what was typed" do
    Team.create!(name: "Porto Combo", owner: @rui.user)
    sign_in(@ines.user)
    change(name: "porto combo", location: "Porto", links: { discord: "mesa" }, logo: picture("not-an-image.txt"))
    assert_response :unprocessable_entity
    assert_select "[role=alert] li", 3
    assert_select "[role=alert] li", text: "Name has already been taken"
    assert_select "[role=alert] li", text: /Discord must be a full address/
    assert_select "form[action=?]", "/teams/mesa-quatro"
    assert_select "input[name='team[name]'][value='porto combo']"
    assert_select "input[name='team[links][discord]'][value=mesa]"
    assert_equal ["Mesa Quatro", "Lisboa"], [@team.reload.name, @team.location]
  end

  test "a site admin corrects a page that is not theirs" do
    admin = community_player("Admin").user
    admin.update_columns(admin: true) # rubocop:disable Rails/SkipsModelValidations
    sign_in(admin)
    get team_path(@team)
    assert_select "a[data-team-edit]"
    change(description: "")
    assert_redirected_to team_path(@team)
    assert_nil @team.reload.description
    assert_equal admin, AuditEvent.for_action("team_page_changed").sole.actor_user
  end

  test "the editing goes with the captaincy" do
    sign_in(@ines.user)
    delete team_membership_path(@team.memberships.find_by!(user: @ines.user))
    get edit_team_path(@team)
    assert_response :not_found
    sign_in(@rui.user)
    get edit_team_path(@team)
    assert_response :success
  end

  test "two teams whose names make the same address" do
    sign_in(community_player("Somebody").user)
    post teams_path, params: { team: { name: "Mesa-Quatro" } }
    assert_equal "mesa-quatro-2", Team.find_by!(name: "Mesa-Quatro").slug
  end

  private

  def sign_in(user)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end

  def change(**attributes) = patch(team_path(@team), params: { team: attributes })

  def picture(name) = fixture_file_upload(name, name.end_with?("jpg") ? "image/jpeg" : "text/plain")
end
