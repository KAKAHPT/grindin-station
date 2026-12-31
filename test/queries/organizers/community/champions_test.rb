# frozen_string_literal: true

require "test_helper"

module Organizers
  class Community
    class ChampionsTest < ActiveSupport::TestCase
      include CommunityWorld
      include Collaborators

      setup do
        travel_to Time.zone.local(2026, 12, 31, 12)
        @organizer = other_organizer
        @rita = community_player("Rita")
        @marek = community_player("Marek")
      end

      def rows = Community.new(@organizer).champions.rows

      test "most wins first, then the newest win, each with the tournaments won, newest first" do
        first = played([@rita, @marek], on: "2026-03-01")
        second = played([@rita], on: "2026-10-01")
        third = played([@marek], on: "2026-11-01")
        fourth = played([elena = community_player("Elena")], on: "2026-12-01")

        assert_equal([[@rita, 2], [elena, 1], [@marek, 1]].map { |player, wins| [player.name, wins] },
                     rows.map { |row| [row.name, row.wins] })
        assert_equal [[second, first], [fourth], [third]], rows.map(&:events)
        assert_equal Date.new(2026, 10, 1), rows.first.last_on
      end

      test "winners without an account or with a removed one are listed by name, one line each, not to be chosen" do
        gone = community_player("Gone")
        played(["By hand"])
        played(["By hand"])
        played([gone])
        Accounts::Anonymize.call(user: gone.user)

        assert_equal ["By hand", "By hand", I18n.t("accounts.removed_player")], rows.map(&:name).sort
        assert_equal [nil], rows.map(&:member).uniq
      end

      test "a champion the site hides keeps the win and nothing else" do
        played([community_player("Hidden", country: "PT", visibility: "private")])

        assert_equal(["Hidden", nil, false],
                     rows.first.then { |row| [row.name, row.member.country, row.member.visible] })
      end

      test "a tournament without places has no champion" do
        played([@rita]).event_participants.update_all(final_position: nil) # rubocop:disable Rails/SkipsModelValidations

        assert_empty rows
      end
    end
  end
end
