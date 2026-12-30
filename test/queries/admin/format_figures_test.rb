# frozen_string_literal: true

require "test_helper"

module Admin
  class FormatFiguresTest < ActiveSupport::TestCase
    setup do
      Event.update_all(state: Tournament.states[:canceled]) # rubocop:disable Rails/SkipsModelValidations
      @organizer = event_organizers(:standard_organizer)
    end

    test "played, in the last three months, to come and the players with an account" do
      event("casual", state: :finished, start: 1.month.ago)
      event("casual", state: :finished, start: 5.months.ago)
      event("casual", state: :registration_open, start: 2.weeks.from_now)
      event("casual", state: :draft, start: 2.weeks.from_now)
      event("bracket_3", state: :finished, start: 1.month.ago)

      casual = FormatFigures.new.fetch("casual")
      assert_equal [2, 1, 1], [casual.played, casual.recent, casual.to_come]
      entries = EventParticipant.counted.joins(:event, :player).where.not(players: { user_id: nil })
      assert_equal entries.where(events: { game_format: "casual", state: Tournament.states[:finished] })
        .distinct.count(:player_id), casual.players
      assert_operator casual.players, :>, 0
    end

    test "a format nobody plays has zeros; an old row with a 1v1 format on pods is cEDH's" do
      assert_equal [0, 0, 0, 0], FormatFigures.new.fetch("bracket_1").to_h.values
      event("standard", state: :finished, start: 1.month.ago)
      assert_equal 1, FormatFigures.new.fetch("multiplayer").played
    end

    test "a long league that has just ended is recent" do
      event("casual", state: :finished, start: 5.months.ago).update_columns(end_time: 2.days.ago) # rubocop:disable Rails/SkipsModelValidations
      assert_equal 1, FormatFigures.new.fetch("casual").recent
    end

    test "events off the site are left out" do
      event("casual", state: :finished, start: 1.month.ago).update_columns(hidden_by_admin: true) # rubocop:disable Rails/SkipsModelValidations
      assert_equal 0, FormatFigures.new.fetch("casual").played
    end

    private

    def event(game_format, state:, start:)
      TournamentBuilder.build(players: 4, organizer: @organizer, state: state).tap do |event|
        event.update_columns(game_format: game_format, start_time: start, end_time: start + 1.day) # rubocop:disable Rails/SkipsModelValidations
      end
    end
  end
end
