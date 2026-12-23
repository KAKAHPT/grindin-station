# frozen_string_literal: true

require "test_helper"

# The review of 2026-12-22: places where a page hid what comes next, or offered what it then refused.
class ClearWordsAndButtonsTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength -- one test per place
  setup do
    @organizer = event_organizers(:standard_organizer)
    @event = TournamentBuilder.build(players: 3, organizer: @organizer, state: :registration_open)
    @event.update_columns(start_time: 5.days.from_now, end_time: 6.days.from_now) # rubocop:disable Rails/SkipsModelValidations
    @user = User.create!(name: "Rita Grind", email_address: "rita@example.com", password: "password123")
  end

  def sign_in(user = @user)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end

  def enter(event, user, **values)
    entry = event.event_participants.create!(player: user.player || Player.create!(user: user), accepted_terms: true)
    entry.update_columns(values) if values.any? # rubocop:disable Rails/SkipsModelValidations
    entry
  end

  test "Sign in to register comes back to the event, by password" do
    get play_event_path(@event.slug, locale: :pt)
    link = css_select("[data-registration] a[href*='session/new']").first["href"]
    get link
    sign_in

    assert_redirected_to play_event_url(@event.slug, locale: :pt)
  end

  test "it comes back through a new account too" do
    get new_session_path(return_to: play_event_path(@event.slug))
    post registrations_path, params: { user: { name: "Ana", email_address: "ana@example.com", password: "password123",
                                               password_confirmation: "password123" } }
    get confirmation_path(User.find_by(email_address: "ana@example.com").generate_token_for(:email_confirmation))

    assert_redirected_to play_event_url(@event.slug)
  end

  test "it never leads to another site, nor to an address that only takes a form" do
    get new_session_path(return_to: "https://example.org/bad")
    sign_in
    assert_redirected_to root_url

    # Too long to keep: dropped, never kept unchecked (it broke the sign-in itself).
    delete session_path
    get new_session_path(return_to: "https://example.org/#{'a' * 1000}")
    sign_in
    assert_redirected_to root_url

    delete session_path
    post event_save_path(@event), headers: { "Referer" => play_event_url(@event.slug) }
    assert_redirected_to new_session_path
    sign_in
    assert_redirected_to play_event_url(@event.slug)
  end

  test "the page one is on wins over an older address" do
    get my_events_path
    get new_session_path(return_to: play_event_path(@event.slug))
    sign_in
    assert_redirected_to play_event_url(@event.slug)
  end

  test "a full league says so in place of the form" do
    league = LeagueBuilder.build(players: 4, organizer: @organizer, maximum_participants: 4)
    get league_path(league.slug)
    assert_select "[data-registration=full]", text: I18n.t("play.events.full")
    sign_in
    get league_path(league.slug)
    assert_select "[data-registration=full]"
    assert_select "form[data-registration=open]", count: 0
  end

  test "the list offers Register only to who may use it" do
    row = "[data-upcoming-event='#{@event.slug}']"
    get events_path(view: "list")
    assert_select "#{row} [data-register]"
    @event.update_columns(invitation_only: true) # rubocop:disable Rails/SkipsModelValidations
    get events_path(view: "list")
    assert_select "#{row} [data-register]", count: 0
    assert_select "#{row} [data-invitation-only]", text: I18n.t("invitations.chip")

    @event.update_columns(invitation_only: false) # rubocop:disable Rails/SkipsModelValidations
    enter(@event, @user, dropped: true)
    sign_in
    get events_path(view: "list")
    assert_select "#{row} [data-register]", count: 0
    get play_event_path(@event.slug)
    assert_select "[data-registration] [data-dropped]"
  end

  test "a player's ticket says when check-in opens" do
    @event.update_columns(self_check_in_enabled: true, check_in_opens_hours_before: 2) # rubocop:disable Rails/SkipsModelValidations
    enter(@event, @user)
    sign_in
    get events_path(view: "grid")

    assert_select "[data-upcoming-event='#{@event.slug}'] [data-state-line=check_in]"
  end

  test "a closed registration says it is closed" do
    @event.update_columns(state: Tournament.states[:registration_closed]) # rubocop:disable Rails/SkipsModelValidations
    get play_event_path(@event.slug, locale: :en)
    assert_select "[data-registration-state]", text: I18n.t("play.events.state.registration_closed")
  end

  test "the rules are asked about only when there are rules" do
    sign_in
    get play_event_path(@event.slug)
    assert_select "[data-registration] input[type=checkbox]", count: 0
    post tournament_event_participants_path(@event), params: { event_participant: { accepted_terms: "1" } }
    assert @event.event_participants.exists?(player: @user.reload.player)

    @event.update!(rules: "No proxies.")
    @event.event_participants.where(player: @user.player).delete_all
    get play_event_path(@event.slug)
    assert_select "[data-registration] input[type=checkbox][required]"
    assert_select "a[data-read-rules][href='#event-rules']"
    assert_select "#event-rules"
  end

  test "a league's rules are one tap away from its Tables tab too" do
    league = LeagueBuilder.build(players: 4, organizer: @organizer, rules: "No proxies.")
    sign_in
    get league_path(league.slug)
    assert_select "a[data-read-rules][href='#league-rules']"
    assert_select "#league-rules"

    get league_path(league.slug, tab: "tables")
    assert_select "#league-rules", count: 0
    assert_select "a[data-read-rules][href='#{league_path(league.slug, anchor: 'league-rules')}']"
  end

  test "the tournament's buttons speak the reader's language and the start opens round 1" do
    @event.update_columns(state: Tournament.states[:registration_closed]) # rubocop:disable Rails/SkipsModelValidations
    @event.event_participants.create!(player_name: "Quatro", player_email: "quatro@example.com", accepted_terms: true)
    sign_in(@organizer.user)
    get organizer_tournament_path(@event, locale: :pt)
    assert_select "[data-overview-next] button", text: "Iniciar o torneio"
    patch organizer_tournament_path(@event), params: { tournament: { state: "swiss" } }

    assert_redirected_to organizer_tournament_round_path(@event, @event.rounds.first)
    get organizer_tournament_path(@event, locale: :pt)
    assert_select "[data-overview-next]", text: /ronda pronta a publicar/
  end

  test "a store asking to organize learns it needs an account, and signed in asks for its own" do
    answers = { name: "Loja", email: "loja@example.com", kind: WaitlistSignup::KINDS.first,
                events_per_month: WaitlistSignup::EVENTS_PER_MONTH.first,
                players_per_event: WaitlistSignup::PLAYERS_PER_EVENT.first,
                description: "We run cEDH every Friday night." }
    post waitlist_signups_path, params: { waitlist_signup: answers }, as: :turbo_stream
    assert_select "[data-waitlist-account]"

    sign_in
    answers[:email] = "other@example.com"
    post waitlist_signups_path, params: { waitlist_signup: answers }, as: :turbo_stream
    assert_select "[data-waitlist-account]", count: 0
    assert WaitlistSignup.exists?(email: @user.email_address)
    assert_not WaitlistSignup.exists?(email: "other@example.com")
  end

  test "prices in reais, offered first to an organizer in Brazil" do
    @organizer.user.update_columns(country: "BR") # rubocop:disable Rails/SkipsModelValidations
    sign_in(@organizer.user)
    get new_organizer_tournament_path
    assert_select "select[name='tournament[currency]'] option[selected][value=real]", text: "R$"

    @event.update_columns(price: 1050.5, currency: 2) # rubocop:disable Rails/SkipsModelValidations
    get play_event_path(@event.slug)
    assert_includes css_select("[data-about], main").text, "R$ 1.050,50"
    assert_includes response.body, '"priceCurrency":"BRL"'
  end

  test "the new event form says it goes on the site at once" do
    sign_in(@organizer.user)
    get new_organizer_tournament_path(locale: :en)
    assert_select "[data-public-at-once]"
    get edit_organizer_tournament_path(@event, locale: :en)
    assert_select "[data-public-at-once]", count: 0
  end
end
