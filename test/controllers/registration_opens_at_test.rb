# frozen_string_literal: true

require "test_helper"

# Registration opens at a set time (owner, 2026-12-17, "Visível, com a hora"): the event is listed with the opening
# time where Register goes, nobody can register before it, and at that time Register is there by itself.
class RegistrationOpensAtControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
  setup do
    @organizer = event_organizers(:standard_organizer)
    @opens = Time.zone.parse("2030-03-20 18:00")
    @tournament = TournamentBuilder.build(players: 0, organizer: @organizer, state: :registration_open)
    @tournament.update!(start_time: @opens + 3.days, end_time: @opens + 4.days, registration_opens_at: @opens)
    @user = User.create!(name: "Nova", email_address: "nova-#{SecureRandom.hex(4)}@example.com",
                         password: "password123", confirmed_at: Time.current)
  end

  test "before the opening time the event page says when registration opens and has no form" do
    travel_to(@opens - 1.day) do
      sign_in @user
      get play_event_path(@tournament.slug)

      assert_select "[data-registration] [data-registration-opens]", text: "Registration opens on 20 Mar at 18:00."
      assert_select "[data-registration] form[action=?]", tournament_event_participants_path(@tournament), count: 0
    end
  end

  test "at the opening time the same page has the form" do
    travel_to(@opens + 1.minute) do
      sign_in @user
      get play_event_path(@tournament.slug)

      assert_select "[data-registration-opens]", count: 0
      assert_select "[data-registration] form[action=?]", tournament_event_participants_path(@tournament)
    end
  end

  test "the page carries the seconds left so it can reload itself at the opening time" do
    travel_to(@opens - 90.seconds) do
      get play_event_path(@tournament.slug)

      assert_select "[data-registration-opens][data-controller=opens-at][data-opens-at-seconds-value=?]", "90"
    end
  end

  test "registering before the opening time is refused, then accepted at it" do
    travel_to(@opens - 1.hour) do
      sign_in @user
      assert_no_difference -> { @tournament.event_participants.count } do
        post tournament_event_participants_path(@tournament), params: { event_participant: { accepted_terms: "1" } }
      end
      assert_equal "Registration is not open yet.", flash[:alert]
    end

    travel_to(@opens) do
      assert_difference -> { @tournament.event_participants.count }, 1 do
        post tournament_event_participants_path(@tournament), params: { event_participant: { accepted_terms: "1" } }
      end
    end
  end

  test "the ticket and the list row say Opens with the time and offer no Register" do
    travel_to(@opens - 1.day) do
      get events_path
      assert_select "[data-state-line=opens]", text: "Opens 20 Mar, 18:00"

      get events_path(view: "list")
      assert_select "[data-event-row] [data-state-line=opens]", text: "Opens 20 Mar, 18:00"
      assert_select "[data-event-row] [data-register]", count: 0
    end
  end

  test "the header's eyebrow names the opening time instead of Registration open" do
    travel_to(@opens - 1.day) do
      get play_event_path(@tournament.slug)
      assert_select ".evhead-eyebrow", text: /\AOpens 20 Mar, 18:00/
    end
  end

  test "a league says when registration opens and refuses a sign-up before it" do
    league = LeagueBuilder.build(players: 0, organizer: @organizer, state: :registration_open)
    league.update!(start_time: @opens + 1.day, end_time: @opens + 30.days, registration_opens_at: @opens)

    travel_to(@opens - 1.day) do
      sign_in @user
      get league_path(league)
      assert_select "[data-league-registration] [data-registration-opens]",
                    text: "Registration opens on 20 Mar at 18:00."
      assert_select "[data-league-registration] form[data-registration=open]", count: 0

      assert_no_difference -> { league.event_participants.count } do
        post league_registration_path(league), params: { accepted_terms: "1" }
      end
      assert_equal "Registration is not open yet.", flash[:alert]
    end
  end

  test "the organizer sets the opening time on the tournament settings" do
    sign_in users(:organizer_user)
    tournament = events(:medium_tournament)
    get edit_organizer_tournament_path(tournament)
    assert_select "input[type='datetime-local'][name='tournament[registration_opens_at]']"

    opens = tournament.start_time - 2.days
    patch organizer_tournament_path(tournament),
          params: { tournament: { registration_opens_at: opens.strftime("%Y-%m-%dT%H:%M") } }

    assert_equal opens.change(sec: 0), tournament.reload.registration_opens_at
  end

  test "an opening time after the end is refused on the form" do
    sign_in users(:organizer_user)
    tournament = events(:medium_tournament)
    patch organizer_tournament_path(tournament),
          params: { tournament: { registration_opens_at: (tournament.end_time + 1.day).strftime("%Y-%m-%dT%H:%M") } }

    assert_response :unprocessable_content
    assert_nil tournament.reload.registration_opens_at
  end

  test "the organizer sets the opening time on the league form" do
    sign_in users(:organizer_user)
    league = leagues(:standard_league)
    get edit_organizer_league_path(league)
    assert_select "input[type='datetime-local'][name='league[registration_opens_at]']"

    opens = league.start_time - 1.day
    patch organizer_league_path(league),
          params: { league: { registration_opens_at: opens.strftime("%Y-%m-%dT%H:%M") } }

    assert_equal opens.change(sec: 0), league.reload.registration_opens_at
  end

  private

  def sign_in(user)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end
end
