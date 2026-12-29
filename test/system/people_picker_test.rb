# frozen_string_literal: true

require "application_system_test_case"

# The names under a field while one types: with the keyboard, the mouse and a finger, on every form that has them.
class PeoplePickerSystemTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength
  EDGES = <<~JS
    (() => {
      const list = document.querySelector(".pk-list:popover-open").getBoundingClientRect()
      return [list.left, innerWidth - list.right, list.top, innerHeight - list.bottom].every((room) => room >= 0)
    })()
  JS

  setup do
    Capybara.reset_sessions!
    @organizer = event_organizers(:standard_organizer)
    @event = TournamentBuilder.build(players: 4, organizer: @organizer, state: :registration_open)
    @pedro = person("Pedro Albuquerque", country: "PT")
    person("Pedro Alves")
    @event.event_staff.create!(user: person("Pedro Juiz"), role: "judge")
  end

  def person(name, **)
    User.create!(name: name, email_address: "#{name.parameterize}@example.org", password: "password123", **)
  end

  def names = all(".pk-list:popover-open .pk-row b").map(&:text)

  test "the names come while one types, a swapped letter too; Enter takes the first and the staff has them" do
    sign_in_as(@organizer.user)
    visit organizer_tournament_staff_index_path(@event)
    field = find_field("Name")
    field.send_keys("p")
    assert_no_selector ".pk-list:popover-open"
    field.send_keys("ed")
    assert_selector ".pk-row", count: 3
    assert_equal ["Pedro Albuquerque", "Pedro Alves", "Pedro Juiz"], names
    assert_selector ".pk-row[aria-disabled=true]", text: "Already on the staff"
    assert page.evaluate_script(EDGES), "the whole list is on the screen, over the card"

    field.send_keys(:escape)
    assert_no_selector ".pk-list:popover-open"
    field.set("pedor alb")
    assert_selector ".pk-row[aria-selected=true]", text: "Pedro Albuquerque"
    field.send_keys(:enter)
    assert_selector ".pk-chosen b", text: "Pedro Albuquerque"
    assert_current_path organizer_tournament_staff_index_path(@event)
    assert_equal 1, @event.event_staff.count, "Enter picks, it does not send"

    click_on "Add to staff"
    assert_selector "[data-staff] tr", text: "@#{@pedro.handle}"
    assert_no_text @pedro.email_address
  end

  test "the arrows pass over who is in already, the cross asks again, and a name not picked is not sent by Enter" do
    sign_in_as(@organizer.user)
    visit organizer_tournament_staff_index_path(@event)
    field = find_field("Name")
    field.send_keys("pedro")
    assert_selector ".pk-row", count: 3
    field.send_keys(:down, :down)
    assert_selector ".pk-row[aria-selected=true]", text: "Pedro Albuquerque"
    find(".pk-row", text: "Pedro Juiz").click
    assert_no_selector ".pk-chosen", text: "Pedro"
    find(".pk-row", text: "Pedro Alves").click
    find("[aria-label='Change person']").click
    assert_field "Name", with: "", focused: true

    find_field("Name").set("zzzz")
    assert_text "Nobody with that name"
    find_field("Name").send_keys(:enter)
    assert_field "Name", with: "zzzz"
    find_field("Name").set("pedro")
    click_on "Add to staff"
    assert_equal "Pick a name from the list.", find_field("Name").evaluate_script("this.validationMessage")
    assert_equal 1, @event.event_staff.count
  end

  test "Enter never takes somebody from the letters before" do
    sign_in_as(@organizer.user)
    visit organizer_tournament_staff_index_path(@event)
    find_field("Name").send_keys("ped")
    assert_selector ".pk-row[aria-selected=true]", text: "Pedro Albuquerque"
    page.execute_script("window.fetch = () => new Promise(() => {})") # the answer never comes
    find_field("Name").send_keys("ro alves", :enter)
    assert_field "Name", with: "pedro alves"
    assert_no_selector ".pk-chosen"
  end

  test "a ticket's holder typed and not picked is not saved as nobody" do
    @event.update!(road_ticket_count: 1)
    Tournament.where(id: @event.id).update_all(state: "finished") # rubocop:disable Rails/SkipsModelValidations
    sign_in_as(@organizer.user)
    visit edit_organizer_tournament_path(@event)
    field = first("[data-road-holders] .pk-typed")
    field.send_keys("zzzz")
    assert_equal "Pick a name from the list.", field.evaluate_script("this.validationMessage")
    field.set("")
    assert_equal "", field.evaluate_script("this.validationMessage")
  end

  test "in the Add player window on a small screen the list is seen and the page behind stays" do
    use_phone_viewport(width: 390, height: 400) # as with the keyboard up
    sign_in_as(@organizer.user)
    visit organizer_tournament_event_participants_path(@event, layout: "application")
    click_link "Add player"
    find("[data-add-player-target=tab][data-mode=name]").click
    before = page.evaluate_script("scrollY")
    find_field("Player name").send_keys("pedro")
    assert_selector ".pk-row", count: 3
    assert page.evaluate_script(EDGES)
    assert_equal before, page.evaluate_script("scrollY")
  end

  test "on a phone a finger picks from the league's Staff tab and the list stays inside the screen" do
    use_phone_viewport(width: 360, height: 640)
    league = LeagueBuilder.build(players: 5, organizer: @organizer)
    sign_in_as(@organizer.user)
    visit organizer_league_path(league, tab: "staff")
    find_field("Name").send_keys("pedro al")
    assert_selector ".pk-row", count: 2
    assert page.evaluate_script(EDGES)
    under = <<~JS
      document.querySelector(".pk-list:popover-open").getBoundingClientRect().top >=
        document.activeElement.getBoundingClientRect().bottom
    JS
    assert page.evaluate_script(under), "right under the field, the page having made room"
    find(".pk-row", text: "Pedro Alves").click
    assert_selector ".pk-chosen b", text: "Pedro Alves"
    click_on "Add to staff"
    assert_selector "[data-staff-row]", text: "Pedro Alves"
  end

  test "Add player: by name and by e-mail, each tab with its own pick" do
    sign_in_as(@organizer.user)
    visit organizer_tournament_path(@event)
    click_link "Roster"
    click_link "Add player"
    find("[data-add-player-target=tab][data-mode=name]").click
    find_field("Player name").send_keys("albu")
    find(".pk-row", text: "Pedro Albuquerque").click
    find("[data-add-player-target=tab][data-mode=email]").click
    fill_in "Player e-mail", with: "new@example.org"
    assert_equal "", find("[data-add-player-target=playerId]", visible: :all).value
    find("[data-add-player-target=tab][data-mode=name]").click
    assert_selector ".pk-chosen b", text: "Pedro Albuquerque"
    check "Player has read and accepted event rules"
    click_button "Add player"
    assert_text "added!"
    assert @event.event_participants.exists?(player: @pedro.player)
  end

  test "Manually: Enter adds the guest typed; a name picked is the account" do
    sign_in_as(@organizer.user)
    visit new_organizer_tournament_event_participant_path(@event)
    find("[data-add-player-target=tab][data-mode=manual]").click
    check "Player has read and accepted event rules"
    find_field("Player name").send_keys("pedro al")
    assert_selector ".pk-row", count: 2
    assert_no_selector ".pk-row[aria-selected=true]"
    find_field("Player name").send_keys(:enter)
    assert_text "added!"
    assert_equal "pedro al", @event.event_participants.order(:created_at).last.player.guest_name

    visit new_organizer_tournament_event_participant_path(@event)
    find("[data-add-player-target=tab][data-mode=manual]").click
    check "Player has read and accepted event rules"
    find_field("Player name").send_keys("pedro alb")
    assert_selector ".pk-row", count: 1
    find_field("Player name").send_keys(:down, :enter)
    assert_selector ".pk-chosen b", text: "Pedro Albuquerque"
    click_button "Add player"
    assert_text "added!"
    assert @event.event_participants.exists?(player: @pedro.player)
  end

  test "Several: the line being typed offers names, and the one picked is written in it" do
    sign_in_as(@organizer.user)
    visit new_organizer_tournament_event_participant_path(@event)
    find("[data-add-player-target=tab][data-mode=list]").click
    names = find_by_id("guest_names")
    names.send_keys("Rui Costa", :enter, "zz", :enter, "pedro alb")
    find(".pk-row", text: "Pedro Albuquerque").click
    assert_equal "Rui Costa\nzz\nPedro Albuquerque @#{@pedro.handle}\n", names.value
    names.send_keys("Marta")
    assert_no_selector ".pk-list:popover-open"
    check "Player has read and accepted event rules"
    click_button "Add player"
    assert_text "4 players added."
    assert @event.event_participants.exists?(player: @pedro.player)
  end

  test "an invitation goes to the name picked, and one already invited can be asked again" do
    @event.update!(invitation_only: true)
    sign_in_as(@organizer.user)
    visit organizer_tournament_invitations_path(@event)
    2.times do |again|
      find_by_id("invite_person").send_keys("pedro alb")
      assert_selector ".pk-row em", text: "Invited already", count: again
      find(".pk-row", text: "Pedro Albuquerque").click
      within("[data-invite-search]") { click_on "Invite" }
      assert_selector "[data-invitation]", text: "Pedro Albuquerque", count: 1
      assert_text(again.zero? ? "Invitation sent to" : "Invitation sent again to")
    end
  end

  test "the captain invites by name; the field is empty again after" do
    captain = users(:player_one)
    team = Team.create!(name: "Lords", owner: captain)
    team.memberships.create!(user: captain, status: "accepted")
    use_phone_viewport(width: 360)
    sign_in_as(captain)
    visit account_path(section: "team")
    find_by_id("team_person").send_keys("pedor alb")
    assert_selector ".pk-row[aria-selected=true]", text: "Pedro Albuquerque"
    assert page.evaluate_script(EDGES)
    find(".pk-row", text: "Pedro Albuquerque").click
    within("[data-team-invite]") { find("button[type=submit], input[type=submit]").click }
    assert_text "Pedro Albuquerque"
    assert_equal "invited", team.memberships.find_by!(user: @pedro).status
    assert_field "team_person", with: ""
  end

  test "an organization is picked from the list the page brings" do
    guest = EventOrganizer.create!(user: @pedro, name: "Loja Dragão")
    sign_in_as(@organizer.user)
    visit organizer_tournament_staff_index_path(@event)
    find_by_id("collab_organizer").send_keys("dargao")
    find(".pk-row", text: "Loja Dragão").click
    within("[data-collaborations]") { click_on I18n.t("organizer.collaborations.invite") }
    assert_selector "[data-collab-row][data-state=pending]", text: "Loja Dragão"
    assert_equal guest, @event.event_collaborations.sole.event_organizer
  end
end
