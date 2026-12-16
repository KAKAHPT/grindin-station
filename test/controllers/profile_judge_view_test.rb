# frozen_string_literal: true

require "test_helper"

# The Judge badge and the Player | Judge views of /p/:handle (judge profile phase 1, 2026-12-09).
class ProfileJudgeViewTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
  setup do
    @judge = users(:player_one)
    @judge.update!(handle: "judge-one", visibility: "public", judge_since: 1.year.ago, judge_kind: "certified",
                   judge_programme: "judge_foundry", judge_level: "Level 2", judge_country: "PT",
                   judge_languages: "Português, English", judge_verified_at: Time.zone.local(2026, 12, 10),
                   judge_public: true, judge_available: true)
    @organizer = event_organizers(:standard_organizer)
  end

  test "a public judge view shows the band, the type line and four penalty cards" do
    judged_event(state: :finished, head: true)

    get profile_path("judge-one", view: "judge")

    assert_response :success
    assert_select "[data-judge-switch] a[aria-current]", text: I18n.t("profiles.judge.switch.judge")
    assert_select "[data-judge-band]" do
      %w[events head_judge calls on_rulings].each do |key|
        assert_select "span", text: I18n.t("profiles.judge.band.#{key}")
      end
    end
    assert_select "[data-judge-type]", text: /Certified judge · Judge Foundry Level 2/
    assert_select "[data-penalty-card]", 4
    assert_select "tr[data-judge-event] [data-judge-role=head]", text: I18n.t("profiles.judge.roles.head")
    assert_select "[data-profile-summary], [data-profile-band]", 0
    newest = Time.current.to_date
    month_year = "%b %Y"
    span = "#{I18n.l(newest << 11, format: month_year)} – #{I18n.l(newest, format: month_year)}"
    assert_select "[data-judge-months-span]", text: span
    assert_select "[data-judge-audit-chip]", 2 do |chips|
      chips.each { |chip| assert_includes chip.text, I18n.t("profiles.judge.last_12_months") }
    end
  end

  test "the badge shows on the profile and in the standings path, never for others" do
    get profile_path("judge-one")
    assert_select "[data-judge-badge]", text: /Judge/

    other = users(:player_two)
    other.update!(handle: "other-one", visibility: "public")
    get profile_path("other-one")
    assert_select "[data-judge-badge]", 0

    tournament = TournamentBuilder.build(players: 3, organizer: @organizer, state: :finished)
    mine = tournament.event_participants.create!(player: @judge.player, accepted_terms: true)
    theirs = tournament.event_participants.create!(player: other.player, accepted_terms: true)
    get play_standing_player_path(tournament.slug, mine)
    assert_select "[data-player-path] [data-judge-badge]", text: /Judge/
    get play_standing_player_path(tournament.slug, theirs)
    assert_select "[data-judge-badge]", 0
  end

  test "a judge who keeps the view private: visitors get the player view, the judge sees it with a note" do
    @judge.update!(judge_public: false)

    get profile_path("judge-one", view: "judge")
    assert_select "[data-judge-switch]", 0
    assert_select "[data-judge-band]", 0
    assert_select "[data-judge-badge]"

    sign_in @judge
    get profile_path("judge-one", view: "judge")
    assert_select "[data-judge-switch]"
    assert_select "[data-judge-hidden-note]"
    assert_select "[data-judge-band]"
  end

  test "hidden results do not hide the judge view" do
    @judge.update!(show_results: false)

    get profile_path("judge-one", view: "judge")

    assert_select "[data-judge-band]"
  end

  test "a revoked judge: no badge, no switch, the judge view is the player view" do
    judged_event(state: :finished)
    @judge.update!(judge_since: nil, judge_kind: nil, judge_verified_at: nil)

    get profile_path("judge-one", view: "judge")

    assert_select "[data-judge-badge]", 0
    assert_select "[data-judge-switch]", 0
    assert_select "[data-judge-band]", 0
  end

  test "with the judges module off: no badge and no switch" do
    Features.switch!(:judges, false)

    get profile_path("judge-one", view: "judge")

    assert_select "[data-judge-badge]", 0
    assert_select "[data-judge-switch]", 0
    assert_select "[data-judge-band]", 0
  end

  test "a judge with no judged events gets the view with dashes" do
    get profile_path("judge-one", view: "judge")

    assert_response :success
    assert_select "[data-judge-band] b", text: "0"
    assert_select "[data-judge-band] b", text: "–"
    assert_select "[data-judge-tile=average]", text: /–/
    assert_select "[data-penalty-card] b", text: "0", count: 4
    assert_select "tr[data-judge-event]", 0
  end

  test "a year narrows the events table" do
    old = judged_event(state: :finished)
    old.update!(start_time: Time.zone.local(2025, 3, 1), end_time: Time.zone.local(2025, 3, 2))
    judged_event(state: :finished)

    get profile_path("judge-one", view: "judge", year: 2025)

    assert_select "tr[data-judge-event]", 1
    assert_select "[data-judge-years] a", text: "2025"
  end

  test "more than six events show six and a Show all link" do
    7.times { judged_event(state: :finished) }

    get profile_path("judge-one", view: "judge")
    assert_select "tr[data-judge-event]", 6
    assert_select "a[data-judge-show-all][href*='all=1']", text: I18n.t("profiles.judge.show_all", count: 7)

    get profile_path("judge-one", view: "judge", all: 1)
    assert_select "tr[data-judge-event]", 7
  end

  private

  def judged_event(state:, head: false)
    tournament = TournamentBuilder.build(players: 4, organizer: @organizer, state: state)
    row = EventStaff.create!(event: tournament, user: @judge, role: "judge")
    row.mark_head_judge!(true) if head
    tournament
  end

  def sign_in(user)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end
end
