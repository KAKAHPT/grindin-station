# frozen_string_literal: true

require "test_helper"

# The phone's My events: one line per event under its month, soonest first, the whole line opening it; what is still to
# be done is said at the end of the line.
class MyEventsAgendaTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength -- one test per rule
  setup do
    travel_to Time.zone.local(2026, 12, 29, 12)
    @organizer = event_organizers(:standard_organizer)
    @user = User.create!(name: "Agenda", email_address: "agenda@example.com", password: "password123")
    @january = event("January Open", Time.zone.local(2027, 1, 9, 10), address: "Rua Augusta 10, Lisboa")
    @february = event("February Open", Time.zone.local(2027, 2, 13, 15), address: "Loja, Braga")
    sign_in_as @user
  end

  test "the events stand under their months with the day, the hour and the town" do
    get my_events_path
    assert_equal ["January 2027", "February 2027"], months
    row = css_select("[data-agenda-row='#{@january.slug}']").sole
    assert_equal "9", row.at_css("[data-agenda-day] b").text
    assert_equal "Sat", row.at_css("[data-agenda-day] small").text
    assert_equal "10:00, Lisboa", row.at_css("[data-agenda-line]").text
    assert_equal play_event_path(@january.slug), row.at_css("h3 a")["href"]
  end

  test "a missing decklist is asked for on the line, and leads to the You card" do
    @january.event_participants.find_by!(player: @user.player).update!(decklist: "https://moxfield.com/decks/abc")
    get my_events_path
    assert_select "[data-agenda-row='#{@january.slug}'] [data-agenda-todo]", count: 0
    assert_select "[data-agenda-row='#{@february.slug}'] a[data-agenda-todo][href=?]",
                  play_event_path(@february.slug, anchor: "you"), text: "Add decklist"
  end

  test "the place on the waiting list is said on the line" do
    entry = @january.event_participants.find_by!(player: @user.player)
    entry.update_columns(waitlisted: true, waitlist_position: 3) # rubocop:disable Rails/SkipsModelValidations
    get my_events_path
    assert_select "[data-agenda-row='#{@january.slug}'] [data-agenda-note=wait]", text: "Waiting list #3"
  end

  test "an event without a date stands last, under its own heading" do
    @january.update!(date_tba: true)
    get my_events_path
    assert_equal ["February 2027", "Date to be announced"], months
    assert_select "[data-agenda-row='#{@january.slug}'] [data-agenda-day]", text: "TBA"
    assert_select "[data-agenda-row='#{@january.slug}'] [data-agenda-line]", text: "Lisboa"
  end

  test "a league says League and where, with no hour" do
    league = LeagueBuilder.build(players: 1, organizer: @organizer, state: :registration_open,
                                 start_time: Time.zone.local(2027, 1, 12), end_time: Time.zone.local(2027, 1, 30),
                                 address: "Loja Grind, Coimbra")
    league.event_participants.first.update!(player: @user.player)
    get my_events_path
    assert_select "[data-agenda-row='#{league.slug}'] [data-agenda-line]", text: "League, Coimbra"
  end

  test "past events say the place and saved ones keep their bookmark" do
    saved = event("Saved Open", Time.zone.local(2027, 3, 6, 10), enrol: false)
    SavedEvent.create!(user: @user, event: saved)
    get my_events_path(show: "saved")
    assert_select "[data-agenda-row='#{saved.slug}'] [data-save-event] [aria-pressed=true]"

    past = TournamentBuilder.build(players: 8, organizer: @organizer)
    past.event_participants.first.update!(player: @user.player)
    past.rounds.create!(type: SwissRound, number: 1)
    TournamentBuilder.play_round!(past, winners: { 1 => 0, 2 => 0 })
    past.event_participants.first.update_columns(final_position: 3) # rubocop:disable Rails/SkipsModelValidations
    past.update_columns(state: Tournament.states.fetch("finished")) # rubocop:disable Rails/SkipsModelValidations
    get my_events_path(show: "past")
    assert_select "[data-agenda-row='#{past.slug}'] [data-my-place]", text: /3rd of 8/
  end

  test "Share gives the list as text, an event and its link per line" do
    get my_events_path
    text = css_select("button[data-agenda-share]").sole["data-agenda-share-text-value"]
    assert_equal ["Sat 9 Jan, 10:00, Lisboa", "January Open", "http://www.example.com#{play_event_path(@january.slug)}"],
                 text.split("\n\n").first.split("\n")
    assert_equal 2, text.split("\n\n").size
  end

  test "the head says how many events the player is registered for, the waiting list left out" do
    entry = @january.event_participants.find_by!(player: @user.player)
    entry.update_columns(waitlisted: true, waitlist_position: 1) # rubocop:disable Rails/SkipsModelValidations
    get my_events_path(q: "february")
    assert_select "[data-list-header] p", text: "Registered for 1 event"
    entry.update_columns(waitlisted: false) # rubocop:disable Rails/SkipsModelValidations
    get my_events_path
    assert_select "[data-list-header] p", text: "Registered for 2 events"
    assert_select "body", text: /Events I play in/, count: 0
  end

  test "an event they were dropped from, or wait for a place in, is not shared as one they are going to" do
    january, february = [@january, @february].map { |event| event.event_participants.find_by!(player: @user.player) }
    january.update_columns(dropped: true) # rubocop:disable Rails/SkipsModelValidations
    get my_events_path
    assert_match(/\ASat 13 Feb/, css_select("button[data-agenda-share]").sole["data-agenda-share-text-value"])
    february.update_columns(waitlisted: true, waitlist_position: 1) # rubocop:disable Rails/SkipsModelValidations
    get my_events_path
    assert_select "[data-agenda-share]", count: 0
  end

  test "nothing to share when nothing is coming" do
    EventParticipant.where(player: @user.player).destroy_all
    get my_events_path
    assert_select "[data-agenda-share]", count: 0
  end

  private

  def months = css_select("[data-agenda] [data-agenda-month]").map { |month| month.text.strip }

  def sign_in_as(user)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end

  def event(name, start, enrol: true, **attributes)
    TournamentBuilder.build(players: 4, organizer: @organizer, state: :registration_open).tap do |event|
      event.update!(name: name, start_time: start, end_time: start + 8.hours, **attributes)
      Registrations::Enroll.call(event: event, player: @user.player) if enrol
    end
  end
end
