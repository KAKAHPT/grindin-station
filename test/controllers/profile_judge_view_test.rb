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

  # The player's page with a judge's figures.
  test "a public judge view: the type under the name, three figures, the events and the record as sentences" do
    judged_event(state: :finished, head: true)

    get profile_path("judge-one", view: "judge")

    assert_response :success
    assert_select "[data-judge-switch] a[aria-current]", text: I18n.t("profiles.judge.switch.judge")
    assert_select "[data-judge-type]", text: "Certified judge · Judge Foundry Level 2 · " \
                                             "Portugal · Português, English · Available for events"
    assert_select "[data-judge-figures]" do
      assert_select "[data-figure=events]", text: /1\s*event/
      assert_select "[data-figure=head_judge].pp-gold", text: /1\s*head judge/
      assert_select "[data-figure=calls]", text: /0\s*calls/
    end
    assert_select "li[data-judge-event] a", 1
    assert_select "li[data-judge-event] [data-judge-role=head]", text: I18n.t("profiles.judge.roles.head")
    assert_select "[data-months] li:last-child i.won", 1
    assert_select "[data-fact=verified]", text: "Verified 10 Dec 2026"
    assert_select "[data-fact=tournaments]", text: "1 tournament"
    assert_select "[data-fact=tournaments] > svg[aria-hidden=true]", 1
    assert_select "[data-profile-figures], [data-commanders], [data-judge-penalties], [data-judge-line]", 0
  end

  test "the rulings' line and the penalties say only what there is" do
    event = judged_event(state: :finished)
    opened = event.start_time + 1.hour
    JudgeCall.create!(event: event, reason: "Rule", status: "closed", acknowledged_by: @judge,
                      acknowledged_at: opened, closed_at: opened + 177)
    2.times do |i|
      Infraction.create!(event: event, player: event.event_participants.to_a[i].player, given_by: @judge,
                         kind: "tournament_errors", category: "tardiness", penalty: "warning", description: "Late")
    end

    get profile_path("judge-one", view: "judge")

    assert_select "[data-judge-line]", text: "2m 57s per ruling · 2m 57s the longest"
    assert_select "[data-judge-penalties] h2", text: /Penalties\s*2/
    assert_select "[data-penalty]", 1
    assert_select "[data-penalty=warning]", text: /Warnings\s*2/
  end

  test "Judge is said once: by the switch, or as a word under the name when the judge view is not shown" do
    get profile_path("judge-one")
    assert_select "[data-judge-switch]", 1
    assert_select "[data-judge-badge]", 0

    @judge.update!(judge_public: false)
    get profile_path("judge-one")
    assert_select "[data-profile-who] [data-judge-badge]", text: "Judge"

    other = users(:player_two)
    other.update!(handle: "other-one", visibility: "public")
    get profile_path("other-one")
    assert_select "[data-judge-badge]", 0
  end

  test "the badge in the standings path, never for others" do
    other = users(:player_two)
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
    assert_select "[data-judge-figures]", 0
    assert_select "[data-judge-badge]"

    sign_in @judge
    get profile_path("judge-one", view: "judge")
    assert_select "[data-judge-switch]"
    assert_select "[data-judge-hidden-note]"
    assert_select "[data-judge-figures]"
  end

  test "a judge may have the profile open on the judge view; Player is then one press away" do
    get profile_path("judge-one")
    assert_select "[data-judge-switch] a[aria-current]", text: "Player"

    @judge.update!(judge_first: true)
    get profile_path("judge-one")
    assert_select "[data-judge-switch] a[aria-current]", text: "Judge"
    assert_select "[data-judge-figures]"
    player = css_select("[data-judge-switch] a").find { |link| link.text == "Player" }["href"]
    get player
    assert_select "[data-judge-switch] a[aria-current]", text: "Player"
    assert_select "[data-judge-figures]", 0

    @judge.update!(judge_public: false)
    get profile_path("judge-one")
    assert_select "[data-judge-figures]", 0
    sign_in @judge
    get profile_path("judge-one")
    assert_select "[data-judge-switch] a[aria-current]", text: "Player"
    @judge.update!(judge_public: true)
    Features.switch!(:judges, false)
    get profile_path("judge-one")
    assert_response :success
    assert_select "[data-judge-figures]", 0
  end

  test "hidden results do not hide the judge view" do
    @judge.update!(show_results: false)

    get profile_path("judge-one", view: "judge")

    assert_select "[data-judge-figures]"
  end

  test "a revoked judge: no badge, no switch, the judge view is the player view" do
    judged_event(state: :finished)
    @judge.update!(judge_since: nil, judge_kind: nil, judge_verified_at: nil)

    get profile_path("judge-one", view: "judge")

    assert_select "[data-judge-badge]", 0
    assert_select "[data-judge-switch]", 0
    assert_select "[data-judge-figures]", 0
  end

  test "with the judges module off: no badge and no switch" do
    Features.switch!(:judges, false)

    get profile_path("judge-one", view: "judge")

    assert_select "[data-judge-badge]", 0
    assert_select "[data-judge-switch]", 0
    assert_select "[data-judge-figures]", 0
  end

  test "a judge with no judged events: zeros, and the note in place of the list" do
    get profile_path("judge-one", view: "judge")

    assert_response :success
    assert_select "[data-judge-figures] b", text: "0", count: 3
    assert_select "[data-judge-no-events]", 1
    assert_select "[data-months], [data-judge-line], [data-judge-penalties], li[data-judge-event]", 0
    assert_select "[data-fact]", 1 # verified on
  end

  test "a year narrows the events table" do
    old = judged_event(state: :finished)
    old.update!(start_time: Time.zone.local(2025, 3, 1), end_time: Time.zone.local(2025, 3, 2))
    judged_event(state: :finished)

    get profile_path("judge-one", view: "judge", year: 2025)

    assert_select "li[data-judge-event]", 1
    assert_select "[data-judge-years] select[name=year] option[selected]", text: "2025"
  end

  test "more than six events show six and a Show all link" do
    7.times { judged_event(state: :finished) }

    get profile_path("judge-one", view: "judge")
    assert_select "li[data-judge-event]", 6
    assert_select "a[data-judge-show-all][href*='all=1']", text: "Show all 7"

    get profile_path("judge-one", view: "judge", all: 1)
    assert_select "li[data-judge-event]", 7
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
