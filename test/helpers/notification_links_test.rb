# frozen_string_literal: true

require "test_helper"

# A player's notice links to a page only while that page is there.
class NotificationLinksTest < ActionView::TestCase
  include NotificationsHelper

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
