# frozen_string_literal: true

require "test_helper"

# The account's Team page: who is in the team, what its captain may do, the teams one can ask to join, and the switch
# that shows the team beside the player's name.
class TeamPageTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength -- one test per case
  setup do
    @captain = users(:player_one)
    @member = users(:player_two)
    @other = users(:player_three)
    @team = Team.create!(name: "Lisbon Lords", owner: @captain)
    @team.memberships.create!(user: @captain, status: "accepted")
    @place = @team.memberships.create!(user: @member, status: "accepted")
  end

  test "the captain sees every member with their country, and Remove on all but themself" do
    @member.update!(country: "ES")
    page_of(@captain)
    assert_select "[data-team-name]", text: "Lisbon Lords"
    assert_select "[data-team-members] li", 2
    assert_select "[data-team-members] li:first-child", text: /#{@captain.display_name}.*Captain/m
    assert_select "[data-team-members] li:last-child small", text: "Spain"
    assert_select "[data-team-members] form", 1
    assert_select "[data-team-members] form[data-turbo-confirm='Remove #{@member.display_name}?']"
  end

  test "whoever creates a team reads first that everyone sees it, judges included; once in one, no more" do
    { en: "Teams are visible to everyone, judges included.",
      pt: "As equipas são visíveis para todos, juízes incluídos.",
      es: "Los equipos son visibles para todos, jueces incluidos." }.each do |locale, words|
      sign_in(@other)
      get account_path(section: "team", locale: locale)
      assert_select "form[data-team-create] input[aria-describedby=team_visible]"
      assert_select "#team_visible", text: words
    end
    page_of(@captain)
    assert_select "#team_visible", 0
  end

  test "a member sees the same people and no Remove, invitation field nor who is waiting" do
    @team.memberships.create!(user: @other, status: "requested")
    page_of(@member)
    assert_select "[data-team-members] li", 2
    assert_select "[data-team-members] form", 0
    assert_select "[data-team-invite], [data-team-pending]", 0
    assert_select "[data-team-leave]"
  end

  test "the captain removes a member, who then has no team; nobody else can" do
    third = @team.memberships.create!(user: @other, status: "accepted")
    sign_in(@member)
    delete team_membership_path(third)
    assert TeamMembership.exists?(third.id)

    sign_in(@captain)
    delete team_membership_path(@place)
    assert_equal "#{@member.display_name} removed from Lisbon Lords.", flash[:bell_notice]
    assert_nil @member.reload.team
  end

  test "an invitation sent is listed, and the captain can take it back" do
    sign_in(@captain)
    post team_memberships_path, params: { team_id: @team.id, handle: " @#{@other.handle.upcase} " }
    page_of(@captain)
    assert_select "[data-team-pending] [data-team-invited]", text: /#{@other.display_name}.*Invited by you/m
    assert_select "[data-team-invited] button[aria-label='Cancel invitation: #{@other.display_name}']"
    delete team_membership_path(@team.memberships.find_by!(user: @other))
    assert_equal "Invitation cancelled.", flash[:bell_notice]
  end

  test "each answer says what happened" do
    asked = @team.memberships.create!(user: @other, status: "requested")
    sign_in(@other)
    delete team_membership_path(asked)
    assert_equal "Request to Lisbon Lords cancelled.", flash[:bell_notice]

    sign_in(@captain)
    delete team_membership_path(@team.memberships.create!(user: @other, status: "requested"))
    assert_equal "Request declined.", flash[:bell_notice]
    patch team_membership_path(@team.memberships.create!(user: @other, status: "requested"))
    assert_equal "#{@other.display_name} is now in Lisbon Lords.", flash[:bell_notice]
  end

  test "leaving says who becomes captain, or that the team ends" do
    page_of(@captain)
    assert_select "[data-team-leave][data-turbo-confirm=?]",
                  "Leave Lisbon Lords? #{@member.display_name} becomes captain."
    @place.destroy!
    page_of(@captain)
    assert_select "[data-team-leave][data-turbo-confirm=?]",
                  "Leave Lisbon Lords? You are the last player, so the team ends."
  end

  test "without a team: the teams and who is in them, a full one cannot be asked, one request at a time" do
    fill(@team)
    small = other_team("Porto Combo")
    page_of(@other)
    assert_select "[data-team-join] li", 2
    assert_select "[data-team-join] li", text: /Lisbon Lords.*Full/m
    assert_select "[data-team-join] form", 1
    assert_select "[data-team-create] input[name='team[name]']"

    post team_memberships_path, params: { team_id: small.id }
    page_of(@other)
    assert_select "[data-team-join] li", text: /Porto Combo.*Waiting for the captain/m
    assert_select "[data-team-join] form", 1
    assert_select "[data-team-join] form input[name=_method][value=delete]"
  end

  test "a team that invited me stands apart, with Accept" do
    @team.memberships.create!(user: @other, status: "invited")
    page_of(@other)
    assert_select "[data-team-invitation]", text: /Lisbon Lords/
    assert_select "[data-team-join] li", 0
  end

  test "a hidden profile is not named to who is outside the team" do
    @member.update!(visibility: "private")
    page_of(@other)
    assert_select "[data-team-join] li small", text: "#{@captain.display_name.split.first} and 1 more"
    page_of(@captain)
    assert_select "[data-team-members]", text: /#{@member.display_name}/
  end

  test "many teams: twenty at a time and a search" do
    25.times { |i| Team.create!(name: format("Squad %02d", i), owner: @captain) }
    page_of(@other)
    assert_select "[data-team-join] li", 20
    get account_path(section: "team", q: "squad 24")
    assert_select "[data-team-join] li", 1
    assert_select "input[type=search][name=q][value='squad 24']"
    get account_path(section: "team", q: "100%")
    assert_select "[data-team-join] li", 0
    assert_select "[data-empty-note]"
  end

  test "the ways to the team's page: a profile, the account and the teams to join" do
    get profile_path(@captain.handle)
    assert_select "[data-profile-who] a[data-team][href=?]", team_path(@team), text: "Lisbon Lords"
    page_of(@member)
    assert_select "[data-team-name] a[href=?]", team_path(@team)
    assert_select "a[data-team-view][href=?]", team_path(@team), text: "View team page"
    assert_select "a[data-team-edit]", 0
    page_of(@captain)
    assert_select "a[data-team-edit][href=?]", edit_team_path(@team), text: "Edit team page"
    page_of(@other)
    assert_select "[data-team-join] b a[href=?]", team_path(@team), text: "Lisbon Lords"
  end

  test "a team only written on the account has no page to open" do
    @other.update!(team: "Old Friends")
    get profile_path(@other.handle)
    assert_select "[data-profile-who] span[data-team]", text: "Old Friends"
  end

  test "the switch shows the team beside the name in the event's lists, only of a public profile" do
    event = event_with(@captain)
    assert_equal ["Lisbon Lords"], teams_in(event)

    sign_in(@captain)
    get account_path(section: "team")
    assert_select "[data-team-shown] [role=switch][aria-checked=true]"
    patch account_path(section: "team"), params: { user: { show_team: false } }
    assert_redirected_to account_path(section: "team")
    assert_empty teams_in(event)
    get account_path(section: "team")
    assert_select "[data-team-shown] [role=switch][aria-checked=false]"

    @captain.update!(show_team: true, visibility: "private")
    assert_empty teams_in(event)
    get account_path(section: "team")
    assert_select "[data-team-shown]", text: /profile is not public/
  end

  test "with teams paused no name carries one" do
    event = event_with(@captain)
    Features.settings = Features.settings.merge(teams: false)
    assert_empty teams_in(event)
  ensure
    Features.settings = nil
  end

  test "accepting takes the player's other requests with it" do
    asked = other_team("Porto Combo").memberships.create!(user: @other, status: "requested")
    invited = @team.memberships.create!(user: @other, status: "invited")
    sign_in(@other)
    patch team_membership_path(invited)
    assert_equal "Lisbon Lords", @other.reload.team
    assert_not TeamMembership.exists?(asked.id)
  end

  test "my own request stays in sight whatever the list or the search shows" do
    25.times { |i| Team.create!(name: format("Squad %02d", i), owner: @captain) }
    last = Team.find_by!(name: "Squad 24")
    last.memberships.create!(user: @other, status: "requested")
    page_of(@other)
    assert_select "[data-team-join] li:first-child", text: /Squad 24.*Waiting for the captain/m
    assert_select "input[type=search][name=q]"
    get account_path(section: "team", q: "nobody")
    assert_select "[data-team-join] li", 1
    assert_select "[data-empty-note]"
  end

  test "a button pressed on an old page does nothing to a place that changed meanwhile" do
    sign_in(@captain)
    delete team_membership_path(@place), params: { was: "invited" }
    assert_equal I18n.t("teams.flash.changed"), flash[:alert]
    assert_equal "accepted", @place.reload.status

    @place.destroy!
    delete team_membership_path(@place)
    assert_redirected_to account_path(section: "team")
    assert_equal I18n.t("teams.flash.changed"), flash[:alert]
    patch team_membership_path(@place)
    assert_redirected_to account_path(section: "team")
  end

  test "every button that ends or accepts a place says what it was drawn for" do
    @team.memberships.create!(user: @other, status: "requested")
    page_of(@captain)
    forms = css_select("form[action*='/team_memberships/']")
    assert_equal 4, forms.size
    assert(forms.all? { |form| form.at_css("input[name=was]") })
  end

  test "a place that goes takes its notices along" do
    sign_in(@other)
    post team_memberships_path, params: { team_id: @team.id }
    assert_equal 1, @captain.notifications.where(kind: "team_requested").count
    delete team_membership_path(@team.memberships.find_by!(user: @other))
    assert_equal 0, @captain.notifications.where(kind: "team_requested").count
  end

  test "inviting who is already here says so" do
    sign_in(@captain)
    [@member, @captain].each do |user|
      post team_memberships_path, params: { team_id: @team.id, handle: user.handle }
      assert_equal "That player is already in the team or waiting for an answer.", flash[:alert]
    end
  end

  test "a blocked player is never made captain" do
    @member.update!(blocked_at: Time.current)
    third = @team.memberships.create!(user: @other, status: "accepted")
    assert_equal @other, @team.successor
    third.destroy!
    assert_nil @team.successor
  end

  test "an invitation left by an earlier captain does not name a profile hidden from the new one" do
    @other.update!(visibility: "private")
    @team.memberships.create!(user: @other, status: "invited")
    page_of(@captain)
    assert_select "[data-team-invited]", text: /Private profile.*Invited by you/m
    assert_select "[data-team-pending]", text: /#{@other.display_name}/, count: 0
  end

  test "the rankings name no team of a hidden profile, nor find it by the team" do
    event = finished_event_with(@member)
    Rankings::Rebuild.call
    [{ team: "Lisbon Lords" }, { q: "Lisbon" }].each do |filter|
      get rankings_path(tab: "points", season: "all", **filter)
      assert_select "main", text: /#{@member.display_name}/
      @member.update!(visibility: "private")
      get rankings_path(tab: "points", season: "all", **filter)
      assert_select "main", text: /#{@member.display_name}/, count: 0
      @member.update!(visibility: "public")
    end
    @member.update!(visibility: "private")
    get rankings_path(tab: "points", season: "all", q: @member.display_name)
    assert_select "main", text: /#{@member.display_name}/
    assert_select ".rk-table", text: /Lisbon Lords/, count: 0
    assert event.finished?
  end

  private

  def sign_in(user)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end

  def page_of(user)
    sign_in(user)
    get account_path(section: "team")
    assert_response :success
  end

  def new_user(name)
    User.create!(name: name, email_address: "#{SecureRandom.hex(4)}@example.com", password: "password123")
  end

  def fill(team)
    (Team::MAX_MEMBERS - team.members.count).times do |i|
      team.memberships.create!(user: new_user("Extra #{i}"), status: "accepted")
    end
  end

  def other_team(name)
    owner = new_user("Owner of #{name}")
    Team.create!(name: name, owner: owner).tap { |team| team.memberships.create!(user: owner, status: "accepted") }
  end

  def event_with(user)
    TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer)).tap do |event|
      event.event_participants.first.player.update!(user: user)
      event.rounds.create!(type: SwissRound, number: 1).update!(published: true, started_at: 5.minutes.ago)
    end
  end

  def finished_event_with(user)
    event = event_with(user)
    event.rounds.first.update_columns(finished_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    event.update_columns(state: "finished") # rubocop:disable Rails/SkipsModelValidations
    event
  end

  # The teams beside the names in the standings, the same as in the pairings.
  def teams_in(event)
    standings = teams_on(play_standings_path(event.slug))
    assert_equal standings, teams_on(play_pairings_path(event.slug))
    standings
  end

  def teams_on(path)
    get path
    css_select("[data-who] [data-who-team]").map { |el| el.text.strip }
  end
end
