# frozen_string_literal: true

require "test_helper"
require "rake"

# Before the judges module is switched on: lists judges who also play the same event, deletes nothing.
class JudgeOverlapsRakeTest < ActiveSupport::TestCase
  setup do
    Rails.application.load_tasks unless Rake::Task.task_defined?("grindin:judge_overlaps")
    Rake::Task["grindin:judge_overlaps"].reenable
  end

  test "lists each judge who also plays the event and deletes nothing" do
    tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                         state: :registration_open)
    user = users(:player_one)
    EventParticipant.create!(event: tournament, player: user.player, accepted_terms: true)
    EventStaff.new(event: tournament, user: user, role: "judge").save!(validate: false)

    output = capture_io { Rake::Task["grindin:judge_overlaps"].invoke }.first

    assert_includes output, "#{tournament.name} (#{tournament.id}) · #{user.name} #{user.email_address}"
    assert_includes output, "1 overlaps"
    assert EventStaff.exists?(event: tournament, user: user)
  end
end
