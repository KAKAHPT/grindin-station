# frozen_string_literal: true

require "test_helper"

# The site admin's decisions on a Judge badge request (judge profile phase 1, 2026-12-09).
class JudgesDecisionsTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper

  setup do
    @admin = users(:admin_user)
    @user = users(:player_one)
    @open_tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                               state: :registration_open)
  end

  test "approve copies the answers, notifies, mails and audits" do
    request = JudgeRequest.create!(certified(@user))

    assert_emails(1) { perform_enqueued_jobs { assert Judges::Approve.call(request, by: @admin) } }
    user = @user.reload
    assert_predicate user, :judge?
    assert_equal ["certified", "judge_foundry", "Level 2", "PT", "Português, English"],
                 [user.judge_kind, user.judge_programme, user.judge_level, user.judge_country, user.judge_languages]
    assert user.judge_verified_at
    assert_equal @admin, request.reload.decided_by
    assert Notification.exists?(user: @user, kind: "judge_approved")
    assert AuditEvent.exists?(action: "judge_approved", subject_id: request.id, actor_user_id: @admin.id)
  end

  test "a decided request is not approved twice" do
    request = JudgeRequest.create!(certified(@user))
    Judges::Approve.call(request, by: @admin)

    assert_equal :not_pending, Judges::Approve.call(request.reload, by: @admin)
    assert_equal 1, Notification.where(kind: "judge_approved").count
  end

  test "decline needs a reason; a judge's declined new request keeps the badge" do
    first = JudgeRequest.create!(certified(@user))
    Judges::Approve.call(first, by: @admin)
    since = @user.reload.judge_since
    second = JudgeRequest.create!(certified(@user).merge(level: "Level 3"))

    assert_equal :reason_needed, Judges::Decline.call(second, by: @admin, reason: " ")
    assert_predicate second.reload, :pending?
    assert Judges::Decline.call(second, by: @admin, reason: "No proof of Level 3")
    assert_equal "No proof of Level 3", second.reload.decline_reason
    assert Notification.exists?(user: @user, kind: "judge_declined")
    assert_predicate @user.reload, :judge?
    assert_equal ["Level 2", since], [@user.judge_level, @user.judge_since]
  end

  test "a judge's approved new request changes the level and keeps judge since" do
    Judges::Approve.call(JudgeRequest.create!(certified(@user)), by: @admin)
    since = @user.reload.judge_since
    travel 1.day
    Judges::Approve.call(JudgeRequest.create!(certified(@user).merge(level: "Level 3")), by: @admin)

    assert_equal ["Level 3", since], [@user.reload.judge_level, @user.judge_since]
  end

  test "revoke clears the badge, keeps staff rows and tells organizers of events not started" do
    request = JudgeRequest.create!(certified(@user))
    Judges::Approve.call(request, by: @admin)
    @user.update!(judge_public: true, judge_first: true)
    EventStaff.create!(event: @open_tournament, user: @user, role: "judge")

    assert Judges::Revoke.call(request.reload, by: @admin)
    assert_not @user.reload.judge?
    assert_not @user.judge_public?
    assert_not @user.judge_first?
    assert_nil @user.judge_level
    assert EventStaff.exists?(event: @open_tournament, user: @user)
    assert Notification.exists?(user: @open_tournament.event_organizer.user, kind: "judge_staff_revoked")
    assert Notification.exists?(user: @user, kind: "judge_revoked")
    assert request.reload.revoked_at
    assert_equal :not_approved, Judges::Revoke.call(request, by: @admin)
  end

  test "revoking one of a judge's approved requests ends them all, so nothing is left to revoke" do
    first = JudgeRequest.create!(certified(@user))
    Judges::Approve.call(first, by: @admin)
    travel 1.day
    second = JudgeRequest.create!(certified(@user).merge(level: "Level 3"))
    Judges::Approve.call(second, by: @admin)

    assert Judges::Revoke.call(first.reload, by: @admin)
    assert_empty @user.judge_requests.approved
    assert_equal :not_approved, Judges::Revoke.call(second.reload, by: @admin)
    assert_equal 1, Notification.where(user: @user, kind: "judge_revoked").count
  end

  private

  def certified(user)
    { user: user, kind: "certified", programme: "judge_foundry", level: "Level 2", credential: "JF-12345",
      experience: "Judging cEDH events in Lisbon since 2023.", country: "PT", languages: "Português, English",
      accepted_conduct: true }
  end
end
