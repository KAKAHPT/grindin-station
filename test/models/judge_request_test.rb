# frozen_string_literal: true

require "test_helper"

# Judge profile phase 1 (2026-12-09): the request a judge sends for the badge.
class JudgeRequestTest < ActiveSupport::TestCase
  test "a certified request needs programme, level and credential" do
    request = JudgeRequest.new(user: users(:player_one), kind: "certified", experience: "x" * 30,
                               country: "PT", accepted_conduct: true)
    assert_not request.valid?
    assert request.errors.of_kind?(:programme, :inclusion)
    assert request.errors.of_kind?(:level, :blank)
    assert request.errors.of_kind?(:credential, :blank)
  end

  test "only the chosen kind's answers are kept" do
    community = JudgeRequest.create!(user: users(:player_one), kind: "community", reference: "Ana, ana@x.pt",
                                     programme: "ijp", level: "L1", credential: "X-1", experience: "x" * 30,
                                     country: "PT", accepted_conduct: true)
    assert_equal [nil, nil, nil], [community.programme, community.level, community.credential]

    certified = JudgeRequest.new(user: users(:player_two), kind: "certified", programme: "ijp", level: "L1",
                                 credential: "X-1", reference: "Ana", experience: "x" * 30, country: "PT",
                                 accepted_conduct: true)
    certified.validate
    assert_nil certified.reference
  end

  test "a community request needs a reference" do
    request = JudgeRequest.new(user: users(:player_one), kind: "community", experience: "x" * 30,
                               country: "PT", accepted_conduct: true)
    assert_not request.valid?
    assert request.errors.of_kind?(:reference, :blank)
  end

  test "experience 30 to 1000 characters and the conduct box are required" do
    request = JudgeRequest.new(user: users(:player_one), kind: "community", reference: "Ana, ana@x.pt",
                               experience: "short", country: "PT", accepted_conduct: false)
    assert_not request.valid?
    assert request.errors.of_kind?(:experience, :too_short)
    assert request.errors.of_kind?(:accepted_conduct, :accepted)
  end

  test "one pending request per user" do
    JudgeRequest.create!(valid_community(users(:player_one)))
    assert_not JudgeRequest.new(valid_community(users(:player_one))).valid?
  end

  test "a declined user may ask again 30 days later" do
    JudgeRequest.create!(valid_community(users(:player_one)).merge(declined_at: 2.days.ago))
    assert_in_delta 28.days.from_now, users(:player_one).judge_request_allowed_at, 5
    travel 29.days
    assert_nil users(:player_one).reload.judge_request_allowed_at
  end

  test "a judge is a user with judge_since" do
    assert_not users(:player_one).judge?
    users(:player_one).update!(judge_since: Time.current)
    assert users(:player_one).judge?
  end

  test "the judges module is off on the real site" do
    assert_not Features.launch.fetch(:judges)
  end

  private

  def valid_community(user)
    { user: user, kind: "community", reference: "Ana, ana@x.pt", experience: "x" * 40, country: "PT",
      languages: "Português", accepted_conduct: true }
  end
end
