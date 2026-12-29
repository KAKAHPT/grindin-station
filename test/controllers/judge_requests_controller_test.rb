# frozen_string_literal: true

require "test_helper"

# The account's Judge card and the request form (judge profile phase 1, 2026-12-09).
class JudgeRequestsControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
  setup { @user = users(:player_one) }

  test "signed out is sent to sign in" do
    get new_judge_request_path
    assert_redirected_to new_session_path
  end

  test "a valid community request is saved, audited and confirmed under the bell" do
    sign_in @user

    assert_difference -> { JudgeRequest.count }, 1 do
      post judge_request_path, params: { judge_request: community }
    end
    assert_redirected_to account_path(section: "judge")
    assert_equal I18n.t("flash.bell.judge_requested"), flash[:bell_notice]
    request = JudgeRequest.last
    assert_equal [@user, "community", "PT"], [request.user, request.kind, request.country]
    assert AuditEvent.exists?(action: "judge_requested", subject_id: request.id)
  end

  # The certification programmes are on hold (2026-12-10): only community requests until a new one starts.
  test "the form asks only for a community request: no certified choice or fields" do
    sign_in @user
    get new_judge_request_path

    assert_select "input[name='judge_request[kind]'][value=certified]", 0
    %w[programme level credential].each { |field| assert_select "[name='judge_request[#{field}]']", 0 }
    assert_select "[name='judge_request[reference]']", 1
  end

  test "a request sent as certified is saved as a community request" do
    sign_in @user
    sent_as_certified = community.merge(kind: "certified", programme: "ijp", level: "L1", credential: "X-1")
    post judge_request_path, params: { judge_request: sent_as_certified }

    request = JudgeRequest.last
    assert_equal ["community", nil, nil, nil], [request.kind, request.programme, request.level, request.credential]
  end

  test "a second request while one is pending is refused" do
    JudgeRequest.create!(community.merge(user: @user, accepted_conduct: true))
    sign_in @user

    assert_no_difference -> { JudgeRequest.count } do
      post judge_request_path, params: { judge_request: community }
    end
    assert_response :unprocessable_content
    message = I18n.t("activerecord.errors.models.judge_request.attributes.base.already_pending")
    assert_select "[role=alert]", text: /#{Regexp.escape(message)}/
  end

  test "declined two days ago: the form says when it opens again and a request is refused" do
    JudgeRequest.create!(community.merge(user: @user, accepted_conduct: true, declined_at: 2.days.ago,
                                         decline_reason: "No reference we could reach"))
    sign_in @user

    get new_judge_request_path
    assert_select "[data-judge-wait]", text: /#{I18n.l(28.days.from_now.to_date, format: :long)}/

    assert_no_difference -> { JudgeRequest.count } do
      post judge_request_path, params: { judge_request: community }
    end
    assert_response :unprocessable_content
  end

  test "the account card shows the pending, declined and judge states" do
    request = JudgeRequest.create!(community.merge(user: @user, accepted_conduct: true))
    sign_in @user

    get account_path(section: "judge")
    assert_select "[data-judge-card] [data-judge-state=pending]",
                  text: /#{I18n.l(request.created_at.to_date, format: :long)}/

    request.update!(declined_at: Time.current, decline_reason: "No reference we could reach")
    get account_path(section: "judge")
    assert_select "[data-judge-card] [data-judge-state=declined]", text: /No reference we could reach/
    assert_select "[data-judge-card] [data-judge-wait]"

    @user.update!(judge_since: Time.current, judge_kind: "certified", judge_programme: "judge_foundry",
                  judge_level: "Level 2", judge_verified_at: Time.current)
    get account_path(section: "judge")
    assert_select "[data-judge-card] [data-judge-state=judge]", text: /Certified judge · Judge Foundry Level 2/
    assert_select "[data-judge-card] input[type=checkbox][name='user[judge_public]']"
    assert_select "[data-judge-card] input[type=checkbox][name='user[judge_available]']"
    assert_select "[data-judge-card] input[type=checkbox][name='user[judge_first]']:not([checked])"
  end

  test "a request lost to a simultaneous one goes back to the account with a note, not an error" do
    sign_in @user
    racing = JudgeRequest.new(community.merge(user: @user))
    racing.define_singleton_method(:save) { |*| raise ActiveRecord::RecordNotUnique, "one pending" }

    JudgeRequest.singleton_class.define_method(:new) { |*| racing }
    begin
      post judge_request_path, params: { judge_request: community }
    ensure
      JudgeRequest.singleton_class.remove_method(:new)
    end

    assert_redirected_to account_path(section: "judge")
    assert_equal I18n.t("flash.alert.judge_request_pending"), flash[:alert]
  end

  test "a judge whose badge was removed is told so on the account card" do
    request = JudgeRequest.create!(community.merge(user: @user, accepted_conduct: true, approved_at: 2.days.ago,
                                                   revoked_at: 1.day.ago))
    sign_in @user

    get account_path(section: "judge")
    assert_select "[data-judge-card] [data-judge-state=revoked]",
                  text: I18n.t("accounts.show.judge.revoked", date: I18n.l(request.revoked_at.to_date, format: :long))
  end

  test "the refusal after a decline says from when a new request may be sent" do
    JudgeRequest.create!(community.merge(user: @user, accepted_conduct: true, declined_at: 2.days.ago,
                                         decline_reason: "No reference we could reach"))
    request = JudgeRequest.new(community.merge(user: @user))

    assert_not request.valid?
    assert_match(/from/, request.errors[:base].join)
  end

  test "the account form turns the judge view on and never sets the badge" do
    sign_in @user

    patch account_path, params: { user: { judge_public: "1", judge_first: "1", judge_since: Time.current.iso8601 } }

    assert @user.reload.judge_public?
    assert_predicate @user, :judge_first?
    assert_nil @user.judge_since
  end

  test "with the judges module off there is no card and no form" do
    Features.switch!(:judges, false)
    sign_in @user

    get account_path(section: "judge")
    assert_select "#judge", count: 0
    get new_judge_request_path
    assert_response :not_found
  end

  private

  def community
    { kind: "community", reference: "Ana Silva, ana@example.com", country: "PT", languages: "Português",
      experience: "I judged the Lisbon cEDH league in 2025.", accepted_conduct: "1" }
  end

  def sign_in(user)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end
end
