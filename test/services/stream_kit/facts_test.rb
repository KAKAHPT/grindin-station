# frozen_string_literal: true

require "test_helper"

module StreamKit
  # What leaves the server for a stream: only what a visitor may see.
  class FactsTest < ActiveSupport::TestCase
    include StreamKitTestHelper

    setup do
      @tournament = streamed_tournament
      @round = @tournament.rounds.first
      @pod = @round.pods.order(:number).first
      @entry = @pod.seatings.order(:order).first.event_participant
      @user = @entry.player.user
    end

    def facts = Facts.for(Tournament.find(@tournament.id))

    test "the round and its tables, in seat order" do
      round = facts[:rounds].sole

      assert_equal ["swiss", 1, false], round.values_at(:kind, :number, :finished)
      assert_equal @pod.seatings.order(:order).pluck(:event_participant_id), round[:tables].first[:seats]
      assert_equal "playing", round[:tables].first[:status]
    end

    test "a round not published yet is not there" do
      @round.update_columns(published: false, started_at: nil) # rubocop:disable Rails/SkipsModelValidations

      assert_empty facts[:rounds]
    end

    test "a result shows only once the table is closed" do
      Win.create!(round: @round, event_participant: @entry)
      @pod.update!(pending_result: { "type" => "Win" }) if @pod.reload.report_status != :completed

      table = facts[:rounds].sole[:tables].first
      closed = Pod.find(@pod.id).report_status == :completed

      assert_equal closed, table[:winner].present?
    end

    test "every table closed gives its winner" do
      TournamentBuilder.play_round!(@tournament, winners: { @pod.number => 0 })
      table = facts[:rounds].sole[:tables].first

      assert_equal ["completed", @entry.id, "win"], [table[:status], table[:winner], table[:results][@entry.id]]
    end

    test "no e-mail, decklist or private link anywhere" do
      @entry.update!(decklist: "https://moxfield.com/decks/secret-deck")
      text = facts.to_json

      assert_not_includes text, "@example.com"
      assert_not_includes text, "secret-deck"
    end

    test "a private profile gives its name and nothing else" do
      @user.update!(country: "PT", visibility: "private")
      person = facts[:people][@entry.id]

      assert_equal @entry.name, person[:name]
      assert_nil person[:country]
      assert_nil person[:account]
      @user.update!(visibility: "public")
      @entry.touch # rubocop:disable Rails/SkipsModelValidations
      assert_equal "PT", facts[:people][@entry.id][:country]
    end

    test "hidden standings give no place, points or order" do
      @tournament.update!(hide_standings_until_finished: true)

      assert @tournament.reload.standings_hidden?
      assert_empty facts[:order]
      assert(facts[:people].values.none? { |person| person.key?(:rank) || person.key?(:points) || person.key?(:rate) })
    end

    test "seats swapped and a round undone are seen at once" do
      Facts.for(@tournament)
      first, second = @round.pods.order(:number).map { |pod| pod.seatings.order(:order).first }
      a, b = [first, second].map(&:event_participant_id)
      Seating.transaction do
        first.update!(event_participant_id: b)
        second.update!(event_participant_id: a)
      end

      assert_equal b, facts[:rounds].sole[:tables].first[:seats].first
      @round.destroy!
      assert_empty facts[:rounds]
    end
  end
end
