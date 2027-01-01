# frozen_string_literal: true

require "test_helper"

# A player's notice links to a page only while that page is there.
class NotificationLinksTest < ActionView::TestCase
  include NotificationsHelper
  include JudgeCenterHelper

  setup do
    @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: :swiss)
    @league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    @round = @tournament.rounds.create!(type: SwissRound, number: 1)
  end

  test "each notice opens its page, a league's only while leagues are on" do
    pages = [play_me_path(@tournament.slug), play_event_path(@tournament.slug)]
    assert_equal pages + [league_path(@league.slug), league_path(@league.slug, tab: "tables")], links

    Features.switch!(:leagues, false)
    assert_equal pages + [nil, nil], links
  end

  test "a missing result names the table and opens the player's own; with the table gone it still reads whole" do
    pod = @round.pods.first
    notice = Notification.create!(user: users(:player_one), kind: "table_result_missing", subject: pod)
    line = notification_line(notice)

    assert_includes line, "The result of your table #{pod.number} at #{@tournament.name} is missing."
    assert_includes line, play_me_path(@tournament.slug)
    pod.destroy!
    assert_equal I18n.t("notifications.table_result_missing_gone"), notification_line(Notification.find(notice.id))
  end

  test "a judge asked for their decision goes to the event's Judge Center" do
    { @tournament => organizer_tournament_judge_calls_path(@tournament),
      @league => organizer_league_path(@league, tab: "judge") }.each do |event, path|
      notice = Notification.new(user: users(:organizer_user), kind: "head_judge_asked",
                                subject: event.judge_calls.create!(reason: "Rules"))

      assert_equal path, notification_target(notice)
      assert_includes notification_line(notice), "A judge asks for your decision at #{ERB::Util.h(event.name)}."
    end
  end

  test "an event taken off the site leaves its notices without a link" do
    [@tournament, @league].each { |event| event.update_columns(state: :canceled) } # rubocop:disable Rails/SkipsModelValidations

    assert_equal [nil] * 4, links
  end

  private

  def links
    round = Round.find(@round.id)
    tournament, league = [@tournament, @league].map { |event| event.class.find(event.id) }
    [["round_published", round], ["event_message", tournament], ["event_message", league],
     ["league_suspended", league]].map do |kind, subject|
      notification_target(Notification.new(user: users(:player_one), kind: kind, subject: subject))
    end
  end
end
