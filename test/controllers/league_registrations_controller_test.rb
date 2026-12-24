# frozen_string_literal: true

require "test_helper"

class LeagueRegistrationsControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
  setup do
    @organizer = event_organizers(:standard_organizer)
    @league = LeagueBuilder.build(players: 4, organizer: @organizer, state: :registration_open, starting_points: 500)
    @user = User.create!(name: "Nova Jogadora", email_address: "nova-#{SecureRandom.hex(4)}@example.com",
                         password: "password123", confirmed_at: Time.current)
  end

  test "a visitor is sent to sign in, a signed-in player sees the form and registers" do
    get league_path(@league)
    assert_select "[data-league-registration] [data-registration=sign_in] a[href=?]",
                  new_session_path(return_to: league_path(@league))

    sign_in
    get league_path(@league, tab: "tables")
    assert_select "[data-tables-visitor] form[data-registration=open][action=?]",
                  league_registration_path(@league, tab: "tables")

    post league_registration_path(@league), params: { accepted_terms: "1" }

    assert_redirected_to league_path(@league.slug)
    participant = @league.event_participants.find_by!(player: @user.player)
    assert_predicate participant, :enrolled?
    assert_equal 500, participant.league_score.to_i
    follow_redirect!
    assert_select "[data-registration=enrolled]"
  end

  # Each form carries the tab it is on, so the answer comes back to that page, refreshed in place (owner, 2026-12-13).
  test "the answer comes back to the tab the form was on; anything else is dropped" do
    sign_in
    post league_registration_path(@league, tab: "about"), params: { accepted_terms: "1" }
    assert_redirected_to league_path(@league.slug, tab: "about")

    patch league_registration_path(@league, tab: "javascript:alert(1)"), params: { event_participant: { decklist: "" } }
    assert_redirected_to league_path(@league.slug)
  end

  test "the rules must be accepted" do
    sign_in

    assert_no_difference -> { @league.event_participants.count } do
      post league_registration_path(@league)
    end
    assert_equal I18n.t("leagues.registration.accept_terms"), flash[:alert]
  end

  # Owner, 2026-12-24: the tournament's line over the button (the count, the price), so About no longer repeats them.
  test "who is not in the league reads the count and the price over the button, About no longer does" do
    @league.update!(price: 2.5, currency: :euro)
    get league_path(@league)

    assert_select "[data-league-registration] .card-title", text: "Registration"
    assert_select "[data-league-registration] [data-counters]", text: "4 registered · 2,50 €"
    assert_select "[data-registration=sign_in] a", text: "Sign in to register"
    assert_select "[data-about] dt", text: "Price", count: 0
    assert_select "[data-about] dt", text: "Players", count: 0

    @league.update!(state: :registration_closed)
    get league_path(@league)

    assert_select "[data-league-registration] [data-counters]", text: "4 registered"
    assert_select "[data-about] dd", text: "2,50 €", count: 1
  end

  test "a league in play still takes players; a closed one does not" do
    @league.update_column(:state, League.states.fetch("play")) # rubocop:disable Rails/SkipsModelValidations
    sign_in
    post league_registration_path(@league), params: { accepted_terms: "1" }
    assert @league.event_participants.exists?(player: @user.player)

    other = LeagueBuilder.build(players: 4, organizer: @organizer, state: :closing)
    post league_registration_path(other), params: { accepted_terms: "1" }
    assert_equal I18n.t("flash.alert.registration_closed"), flash[:alert]
    assert_not other.event_participants.exists?(player: @user.player)
  end

  test "leaving before the start removes the registration" do
    sign_in
    post league_registration_path(@league), params: { accepted_terms: "1" }

    delete league_registration_path(@league)

    assert_not @league.event_participants.exists?(player: @user.player)
    # Told under the bell, not in a banner (owner, 2026-12-08).
    assert_equal "#{@league.name}: you left the league", flash[:bell_notice]
  end

  test "leaving a league in play is a drop that closes the table the player opened" do
    @league.update_column(:state, League.states.fetch("play")) # rubocop:disable Rails/SkipsModelValidations
    sign_in
    post league_registration_path(@league), params: { accepted_terms: "1" }
    participant = @league.event_participants.find_by!(player: @user.player)
    table = Leagues::Tables::Open.call(league: @league, participant: participant)

    delete league_registration_path(@league)

    assert_predicate participant.reload, :dropped?
    assert_predicate table.reload, :closed?
    get league_path(@league)
    assert_select "[data-registration=dropped]"
  end

  test "a player at a full table cannot leave until it is finished" do
    @league.update_column(:state, League.states.fetch("play")) # rubocop:disable Rails/SkipsModelValidations
    sign_in
    post league_registration_path(@league), params: { accepted_terms: "1" }
    participant = @league.event_participants.find_by!(player: @user.player)
    others = @league.event_participants.where.not(id: participant.id).order(:created_at).first(3)
    LeagueBuilder.fill_table!(@league, [participant, *others])

    delete league_registration_path(@league)

    assert_equal I18n.t("leagues.tables.not_allowed.finish_first"), flash[:alert]
    assert_not participant.reload.dropped?
  end

  # The sign-up form has no deck fields (they come once signed up, owner 2026-12-10); a deck sent with it is kept.
  test "a decklist and commanders sent with the sign-up are stored" do
    CommanderCard.create!(name: "Kinnan, Bonder Prodigy")
    sign_in
    get league_path(@league, tab: "tables")
    assert_select "form[data-registration=open] input[name='event_participant[decklist]']", count: 0

    post league_registration_path(@league),
         params: { accepted_terms: "1",
                   event_participant: { decklist: "moxfield.com/decks/abc123",
                                        commanders: ["kinnan, bonder prodigy", ""] } }

    participant = @league.event_participants.find_by!(player: @user.player)
    assert_equal "https://moxfield.com/decks/abc123", participant.decklist
    assert_equal "Kinnan, Bonder Prodigy", participant.commander
  end

  test "a decklist that is not a Moxfield link or an unknown commander refuses the sign-up" do
    sign_in

    assert_no_difference -> { @league.event_participants.count } do
      post league_registration_path(@league),
           params: { accepted_terms: "1", event_participant: { decklist: "https://archidekt.com/decks/1" } }
      post league_registration_path(@league),
           params: { accepted_terms: "1", event_participant: { commanders: ["Not A Real Card"] } }
    end
    assert_redirected_to league_path(@league.slug)
    assert_predicate flash[:alert], :present?
  end

  test "a registered player changes the decklist and commanders until the league ends" do
    CommanderCard.create!(name: "Tymna the Weaver")
    CommanderCard.create!(name: "Kraum, Ludevic's Opus")
    sign_in
    post league_registration_path(@league), params: { accepted_terms: "1" }
    get league_path(@league)
    assert_select "form[data-league-deck-form] input[name='event_participant[decklist]']"

    patch league_registration_path(@league),
          params: { event_participant: { decklist: "https://moxfield.com/decks/xyz",
                                         commanders: ["Tymna the Weaver", "Kraum, Ludevic's Opus"] } }

    assert_equal "#{@league.name}: decklist saved", flash[:bell_notice]
    assert_nil flash[:notice]
    participant = @league.event_participants.find_by!(player: @user.player)
    assert_equal "https://moxfield.com/decks/xyz", participant.decklist
    assert_equal "Tymna the Weaver / Kraum, Ludevic's Opus", participant.commander

    patch league_registration_path(@league), params: { event_participant: { decklist: "not a link" } }
    assert_predicate flash[:alert], :present?
    assert_equal "https://moxfield.com/decks/xyz", participant.reload.decklist

    @league.update_column(:state, League.states.fetch("finished")) # rubocop:disable Rails/SkipsModelValidations
    patch league_registration_path(@league),
          params: { event_participant: { decklist: "https://moxfield.com/decks/new" } }
    assert_equal I18n.t("leagues.registration.deck_closed"), flash[:alert]
    assert_equal "https://moxfield.com/decks/xyz", participant.reload.decklist
  end

  test "someone not registered cannot save a decklist" do
    sign_in
    patch league_registration_path(@league), params: { event_participant: { decklist: "https://moxfield.com/decks/x" } }
    assert_equal I18n.t("flash.alert.not_registered"), flash[:alert]
  end

  private

  def sign_in
    post session_path, params: { session: { email_address: @user.email_address, password: "password123" } }
  end
end
