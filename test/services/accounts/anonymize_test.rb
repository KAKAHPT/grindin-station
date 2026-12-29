# frozen_string_literal: true

require "test_helper"

module Accounts
  class AnonymizeTest < ActiveSupport::TestCase
    setup do
      @user = users(:player_one)
      @user.identities.create!(provider: "google_oauth2", uid: "g-1")
      @user.sessions.create!
      @participant = event_participants(:small_event_participant_one)
    end

    test "replaces personal data and frees the handle" do
      old_digest = @user.password_digest

      assert_same @user, Anonymize.call(user: @user)

      @user.reload
      assert_equal "Removed player", @user.name
      assert_match(/\Adeleted-[0-9a-f-]{36}@removed\.invalid\z/, @user.email_address)
      assert_not_equal old_digest, @user.password_digest
      assert_not @user.authenticate("password123")
      assert_nil @user.handle
      assert @user.anonymized_at.present?
      assert_empty @user.identities
      assert_empty @user.sessions
    end

    test "replaces the player key, which was a hash of the e-mail and name" do
      user = users(:player_one)
      old_key = user.player.key

      Anonymize.call(user: user)

      assert_not_equal old_key, user.player.reload.key
      assert_match(/\Aremoved-\h{24}\z/, user.player.key)
    end

    test "clears a pending new e-mail address" do
      @user.update!(unconfirmed_email: "new-address@example.com")

      Anonymize.call(user: @user)

      assert_nil @user.reload.unconfirmed_email
    end

    # Judge profile (2026-12-09): a removed account keeps no judge request (experience, credential, reference)
    # and no badge.
    test "removes judge requests and the judge badge" do
      @user.judge_requests.create!(kind: "community", experience: "Judged locally for three years at my store.",
                                   reference: "Store owner", country: "PT", accepted_conduct: true)
      @user.update!(judge_since: 1.day.ago, judge_kind: "community", judge_country: "PT", judge_languages: "PT",
                    judge_verified_at: 1.day.ago, judge_public: true, judge_first: true)

      Anonymize.call(user: @user)

      assert_empty @user.reload.judge_requests
      assert_not @user.judge?
      assert_nil @user.judge_kind
      assert_nil @user.judge_languages
      assert_not @user.judge_public?
      assert_not @user.judge_first?
    end

    test "clears the team" do
      @user.update!(team: "Porto Grinders")

      Anonymize.call(user: @user)

      assert_nil @user.reload.team
    end

    test "clears the Wizards e-mail" do
      @user.player.update!(wizards_email: "wiz@example.com")

      Anonymize.call(user: @user)

      assert_nil @user.player.reload.wizards_email
    end

    test "clears the admin flag" do
      @user.update_column(:admin, true) # rubocop:disable Rails/SkipsModelValidations

      Anonymize.call(user: @user)

      assert_not @user.reload.admin?
    end

    test "keeps the player and its event history" do
      player = @user.player
      rank_score = @participant.rank_score

      assert_no_difference [-> { Player.count }, -> { EventParticipant.count }, -> { Result.count }] do
        Anonymize.call(user: @user)
      end

      assert_equal @user, player.reload.user
      assert_equal rank_score, EventParticipant.find(@participant.id).rank_score
    end

    test "the judge calls they opened no longer name them, old ones included" do
      event = @participant.event
      EventStaff.create!(event: event, user: users(:organizer_user), role: "judge")
      user = users(:organizer_user)
      calls =
        [{ kind: "opened_by", name: user.name, user_id: user.id }, { kind: "opened_by", name: user.name },
         { kind: "opened_by", name: "Somebody Else" }].map do |detail|
          JudgeCall.create!(event: event, details: [detail])
        end

      Anonymize.call(user: user)

      assert_equal(["Removed player", "Removed player", "Somebody Else"],
                   calls.map { |call| call.reload.details.first["name"] })
    end

    test "a rename after anonymising keeps the key" do
      Anonymize.call(user: @user)
      key = @user.player.reload.key

      @user.update!(name: "Somebody Else")

      assert_equal key, @user.player.reload.key
    end
  end
end
