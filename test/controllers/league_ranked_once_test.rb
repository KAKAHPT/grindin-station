# frozen_string_literal: true

require "test_helper"

# The league page reads its ranking once per view, whatever the tab (general review, round 3).
class LeagueRankedOnceTest < ActionDispatch::IntegrationTest
  FIELD = /\ASELECT "event_participants"\.\* FROM "event_participants" WHERE "event_participants"\."event_id" = \$1\z/

  test "the page and the ranking are the only two reads of the whole field" do
    league = LeagueBuilder.build(players: 5, organizer: event_organizers(:standard_organizer))
    user = league.event_participants.first.player.user.tap { |player| player.update!(password: "password123") }
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }

    %w[standings mine].each do |tab|
      reads = 0
      counter =
        lambda do |*, payload|
          reads += 1 if payload[:sql].match?(FIELD)
        end
      ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { get league_path(league, tab: tab) }

      assert_response :success
      assert_select "[data-league-win-rate]"
      assert_operator reads, :<=, 2, tab
    end
  end
end
