# frozen_string_literal: true

require "test_helper"

# Judges on the event page's Organizer box, applying from there and being answered on the Staff page.
class JudgeApplicationsControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
  setup do
    organizer = event_organizers(:standard_organizer)
    @event = TournamentBuilder.build(players: 4, organizer: organizer, state: :registration_open)
    @league = LeagueBuilder.build(players: 4, organizer: organizer, state: :registration_open)
    [@event, @league].each do |event|
      event.update!(accepting_judges: true, judges_wanted: 2, judges_offer: "Lunch is on us.")
    end
    @judge = judge("Rita Judge", handle: "rita-judge", judge_public: true)
  end

  test "the Organizer box names the judges, the head judge first, each with a link to a public profile" do
    head = judge("Hugo Head", handle: "hugo-head")
    quiet = judge("Quim Quiet", handle: "quim", visibility: "participants")
    [@event, @league].each do |event|
      [@judge, quiet, head].each { |user| EventStaff.create!(event: event, user: user, role: "judge") }
      event.event_staff.find_by!(user: head).mark_head_judge!(true)
      get page_of(event)

      names = css_select("[data-event-organizer-card] [data-event-judge] b").map { |name| name.text.strip }
      assert_equal ["Hugo Head", "Rita Judge", "Quim Quiet"], names
      assert_select "[data-event-judge=head] small", text: "Head judge", count: 1
      assert_select "[data-event-judge] b a", 2
      assert_select "[data-event-judge] b a[href=?]", profile_path("rita-judge", view: "judge")
      assert_select "[data-judge-offer]", 0
    end
  end

  test "no judges and nobody to ask: no word of judges" do
    get play_event_path(@event.slug)
    assert_select "[data-event-judges]", 0
    log_in users(:player_one)
    get play_event_path(@event.slug)
    assert_select "[data-event-judges]", 0
  end

  test "a judge applies from the page, sees it is waiting and takes it back, in a tournament and a league" do
    log_in @judge
    [@event, @league].each do |event|
      get page_of(event)
      assert_select "[data-judge-offer=open] p", text: "Looking for 2 judges. Lunch is on us."

      post event_judge_application_path(event), params: { judge_application: { message: "Hello" } }
      assert_redirected_to page_of(event)
      follow_redirect!
      assert_select "[data-judge-offer=sent] button[data-judge-withdraw]"
      assert_select "[data-judge-apply]", 0

      delete event_judge_application_path(event)
      follow_redirect!
      assert_select "[data-judge-offer=open]"
    end
  end

  test "waiting while the event needs nobody else: only that it was sent, and the way out" do
    JudgeApplications::Apply.call(event: @event, user: @judge)
    2.times { |i| EventStaff.create!(event: @event, user: judge("Other #{i}"), role: "judge") }
    log_in @judge
    get play_event_path(@event.slug)

    assert_select "[data-judge-offer=sent] button[data-judge-withdraw]"
    assert_select "[data-judges-wanted]", 0
  end

  test "a judge who plays in it reads why they cannot" do
    @event.event_participants.first.player.update_columns(user_id: @judge.id) # rubocop:disable Rails/SkipsModelValidations
    log_in @judge
    get play_event_path(@event.slug)

    assert_select "[data-judge-plays]", text: I18n.t("judge_applications.refused.plays")
    assert_select "[data-judge-apply]", 0
    post event_judge_application_path(@event)
    assert_equal I18n.t("judge_applications.refused.plays"), flash[:alert]
  end

  test "a draft is not there, a visitor signs in first and the module off has no address" do
    post event_judge_application_path(@event)
    assert_redirected_to new_session_path

    log_in @judge
    @event.update_columns(state: :draft) # rubocop:disable Rails/SkipsModelValidations
    post event_judge_application_path(@event)
    assert_response :not_found
    Features.switch!(:judges, false)
    post event_judge_application_path(@league)
    assert_response :not_found
    get page_of(@league)
    assert_select "[data-event-judges]", 0
  end

  test "the owner reads who applied and answers, on the tournament's Staff page and the league's tab" do
    judged_before(@judge)
    other = judge("Otto Other", handle: "otto", visibility: "private")
    [@judge, other].each { |user| user.avatar.attach(io: file_fixture("cover1.jpg").open, filename: "a.jpg") }
    { @event => organizer_tournament_staff_index_path(@event),
      @league => organizer_league_path(@league, tab: "staff") }.each do |event, desk|
      first = JudgeApplications::Apply.call(event: event, user: @judge, message: "All day")
      second = JudgeApplications::Apply.call(event: event, user: other)
      log_in users(:organizer_user)
      get desk

      assert_select "[data-judge-application='#{first.id}']" do
        assert_select "small", text: /Community judge, Portugal\. 1 event, 1 as head judge\./
        assert_select "[data-judge-message]", text: "All day"
        assert_select "a[href=?]", profile_path("rita-judge", view: "judge")
      end
      assert_select "[data-judge-application='#{second.id}'] a", 0
      assert_equal "Community judge, Portugal.", css_select("[data-judge-application='#{second.id}'] small").text.strip
      assert_no_match(/rita-judge@example/, response.body)

      patch polymorphic_path([:accept, :organizer, event, first])
      assert_redirected_to desk
      patch polymorphic_path([:decline, :organizer, event, second])
      get desk
      assert_select "[data-judge-applications]", 0
      assert_equal(%w[accepted declined], [first, second].map { |row| row.reload.state })
      assert_equal [@judge.id], event.event_staff.judges.pluck(:user_id)
    end
  end

  test "only the owner answers, and only their own event's applications" do
    application = JudgeApplications::Apply.call(event: @event, user: @judge)
    helper = judge("Hel Per")
    EventStaff.create!(event: @event, user: helper, role: "organizer")
    log_in helper
    patch accept_organizer_tournament_judge_application_path(@event, application)
    assert_predicate application.reload, :pending?

    log_in users(:organizer_user)
    patch accept_organizer_league_judge_application_path(@league, application)
    assert_response :not_found
    assert_predicate application.reload, :pending?
  end

  test "the settings are on both forms and saved" do
    log_in users(:organizer_user)
    { @event => [edit_organizer_tournament_path(@event), organizer_tournament_path(@event), :tournament],
      @league => [organizer_league_path(@league, tab: "edit"), organizer_league_path(@league), :league] }
      .each do |event, (form, address, key)|
        get form
        assert_select "[data-judge-fields] input[type=checkbox][name='#{key}[accepting_judges]'][checked]"
        patch address, params: { key => { accepting_judges: "0", judges_wanted: "5", judges_offer: "Free entry" } }
        event.reload
        assert_equal [false, 5, "Free entry"], [event.accepting_judges, event.judges_wanted, event.judges_offer]
      end
    Features.switch!(:judges, false)
    get edit_organizer_tournament_path(@event)
    assert_select "[data-judge-fields]", 0
  end

  test "each notice says who and where, and leads to the right page" do
    application = JudgeApplications::Apply.call(event: @event, user: @judge)
    log_in users(:organizer_user)
    get notifications_path
    assert_select "a[href=?]", organizer_tournament_staff_index_path(@event),
                  text: "Rita Judge applied to judge #{@event.name}."

    JudgeApplications::Decide.call(application: application, accept: true, by: users(:organizer_user))
    log_in @judge
    get notifications_path
    assert_select "a[href=?]", organizer_tournament_path(@event), text: "You are now a judge of #{@event.name}."
    @event.event_staff.find_by!(user: @judge).destroy!
    get notifications_path
    assert_select "a[href=?]", organizer_tournament_path(@event), 0
    assert_match I18n.t("notifications.judge_application_accepted_gone"), response.body
    application.update!(state: "declined")
    Notify.create_for([@judge.id], kind: "judge_application_declined", subject: application)
    get notifications_path
    assert_select "a[href=?]", play_event_path(@event.slug)
  end

  private

  def page_of(event) = event.is_a?(League) ? league_path(event.slug) : play_event_path(event.slug)

  def judged_before(user)
    past = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: :finished)
    EventStaff.create!(event: past, user: user, role: "judge", head_judge: true)
  end

  def log_in(user)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end

  def judge(name, **)
    User.create!(name: name, email_address: "#{name.parameterize}@example.com", password: "password123",
                 judge_since: Time.current, judge_kind: "community", judge_country: "PT", **)
  end
end
