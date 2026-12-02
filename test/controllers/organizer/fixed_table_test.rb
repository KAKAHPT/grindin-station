# frozen_string_literal: true

require "test_helper"

module Organizer
  # Roster: fixing a player to one table (accessibility).
  class FixedTableTest < ActionDispatch::IntegrationTest
    setup do
      @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
      @first, @second = @tournament.event_participants.first(2)
      user = users(:organizer_user)
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end

    test "the organizer fixes a player to a table, sees it on the roster, and frees them again" do
      patch fix_table_organizer_tournament_event_participant_path(@tournament, @first), params: { fixed_table: 2 }
      assert_equal 2, @first.reload.fixed_table

      get organizer_tournament_event_participants_path(@tournament, layout: "application")
      assert_select "[data-fixed-table-form] input[name=fixed_table][value='2']"
      assert_includes response.body, "Table 2 fixed"

      patch fix_table_organizer_tournament_event_participant_path(@tournament, @first), params: { fixed_table: "" }
      assert_nil @first.reload.fixed_table
    end

    test "a table already fixed for another player is refused" do
      @first.update!(fixed_table: 2)
      patch fix_table_organizer_tournament_event_participant_path(@tournament, @second), params: { fixed_table: 2 }

      assert_equal I18n.t("flash.alert.table_fixed_taken", table: 2), flash[:alert]
      assert_nil @second.reload.fixed_table
    end
  end
end
