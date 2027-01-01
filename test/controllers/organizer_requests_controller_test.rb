# frozen_string_literal: true

require "test_helper"

# /organize: whoever has an account asks to organize, and follows the request there.
class OrganizerRequestsControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
  include RateLimitStore

  DESCRIPTION = "Store in Lisbon, cEDH on Fridays, about 24 players each time."

  setup { @user = users(:player_one) }

  test "signed out, the page asks to sign in, says why, and comes back to the form" do
    @user.update!(password: "password123")
    { "pt" => "Para pedires para organizar, precisas de uma conta.",
      "es" => "Para pedir organizar, necesitas una cuenta.",
      "en" => "To ask to organize, you need an account." }.each do |locale, line|
      get organizer_request_path(locale: locale)
      assert_redirected_to new_session_path
      follow_redirect!
      assert_select "[data-flash=notice]", text: line
    end

    post session_path, params: { session: { email_address: @user.email_address, password: "password123" } }
    assert_redirected_to organizer_request_url(locale: "en")
  end

  test "the request goes along when the account's e-mail changes, and goes with the account" do
    sign_in @user
    ask
    WaitlistSignup.create!(name: "Old one", email: "new@example.com")
    @user.update!(unconfirmed_email: "new@example.com")
    @user.apply_email_change!

    assert_equal [[@user.name, "new@example.com"]], WaitlistSignup.pluck(:name, :email)
    Accounts::Anonymize.call(user: @user)
    assert_empty WaitlistSignup.all
  end

  test "an account with no request of its own takes the one sent from its new e-mail" do
    WaitlistSignup.create!(name: "Old one", email: "new@example.com")
    @user.update!(unconfirmed_email: "new@example.com")
    @user.apply_email_change!

    assert_equal "Old one", WaitlistSignup.of(@user).name
  end

  test "after a no, the form is back from the first hour of the day the page names" do
    sign_in @user
    WaitlistSignup.create!(name: "A", email: @user.email_address, declined_at: Time.zone.local(2027, 1, 1, 21))

    travel_to(Time.zone.local(2027, 1, 30, 23, 50)) do
      get organizer_request_path
      assert_select "[data-organizer-request=declined]", text: /31 Jan 2027/
    end
    travel_to(Time.zone.local(2027, 1, 31, 0, 10)) do
      get organizer_request_path
      assert_select "[data-organizer-request-form]"
    end
  end

  # Fetched ahead under the mouse, the page would keep itself as the one to come back to after signing in.
  test "the links to it are not fetched ahead" do
    get root_path
    assert_select "a[data-home-organize][data-turbo-prefetch=false]"
    get events_path
    assert_select "[data-organizer-invite] a[data-turbo-prefetch=false]"
  end

  test "the home page's old form, left open, leads to the request" do
    post "/waitlist", params: { waitlist_signup: { name: "A", email: "a@example.com" } }

    assert_redirected_to "/organize"
    assert_response :see_other
    assert_empty WaitlistSignup.all
  end

  test "signed out, nothing is stored" do
    assert_no_difference(-> { WaitlistSignup.count }) { ask }
    assert_redirected_to new_session_path
  end

  test "the form asks four things, never the name nor the e-mail" do
    sign_in @user
    get organizer_request_path

    assert_select "h1", text: "Ask to organize"
    assert_select "form[action=?]", organizer_request_path do
      { kind: "What are you?", events_per_month: "Tournaments per month",
        players_per_event: "Players per tournament" }.each do |field, question|
        assert_select "label[for='organizer_request_#{field}']", text: question
        assert_select "select[name='organizer_request[#{field}]'][required]"
      end
      assert_select "textarea[name='organizer_request[description]'][minlength='30'][maxlength='1000'][required]"
      assert_select "[name*='[name]'], [name*='[email]']", 0
      assert_select "button", text: "Send request"
    end
  end

  test "a request is stored with the account's own name and e-mail, whatever is sent" do
    sign_in @user
    assert_difference(-> { WaitlistSignup.count }, 1) { ask(name: "Other", email: "other@example.com") }

    assert_redirected_to organizer_request_path
    signup = WaitlistSignup.last
    assert_equal [@user.name, @user.email_address], [signup.name, signup.email]
    assert_equal ["store", "3_5", "16_32", DESCRIPTION],
                 [signup.kind, signup.events_per_month, signup.players_per_event, signup.description]
    assert_predicate signup, :approvable?
  end

  test "once sent, the page says so with the day, and a second one changes nothing" do
    sign_in @user
    ask
    get organizer_request_path(locale: "pt")
    assert_select "h1", text: "Pedido enviado"
    assert_select "[data-organizer-request=waiting]", text: /sininho e por e-mail.*Enviado a #{Date.current.day} /m
    assert_select "form[data-organizer-request-form]", 0

    assert_no_difference(-> { WaitlistSignup.count }) { ask(kind: "other") }
    assert_redirected_to organizer_request_path
    assert_equal "store", WaitlistSignup.last.kind
  end

  test "an answer left out or a short description is refused, and what was typed stays" do
    sign_in @user
    [{ kind: "" }, { events_per_month: "weekly" }, { players_per_event: nil }, { description: "I run events." }]
      .each do |bad|
        assert_no_difference(-> { WaitlistSignup.count }) { ask(**bad) }
        assert_response :unprocessable_content
        assert_select "[role=alert]", text: "Answer every question, and tell us about you in 30 to 1000 characters."
      end
    assert_select "textarea", text: "I run events."
    assert_select "select[name='organizer_request[kind]'] option[selected][value=store]"
  end

  test "not approved: the page says when one can ask again, and nothing is sent before" do
    signup = WaitlistSignup.create!(name: "Ana", email: @user.email_address, declined_at: 2.days.ago)
    sign_in @user
    get organizer_request_path
    again = I18n.l(28.days.from_now.to_date, format: "%-d %b %Y")
    assert_select "[data-organizer-request=declined]", text: "You can ask again from #{again}."
    assert_select "form[data-organizer-request-form]", 0

    ask
    assert_not_nil signup.reload.declined_at
  end

  test "thirty days after a no, the same request goes back to the admins as new" do
    signup = WaitlistSignup.create!(name: "Ana", email: @user.email_address, declined_at: 31.days.ago,
                                    created_at: 40.days.ago)
    sign_in @user
    get organizer_request_path
    assert_select "form[data-organizer-request-form]", 1

    assert_no_difference(-> { WaitlistSignup.count }) { ask }
    signup.reload
    assert_predicate signup, :pending?
    assert_in_delta Time.current, signup.created_at, 5.seconds
    assert_equal DESCRIPTION, signup.description
  end

  test "an organizer goes to Organizer mode; one whose access was taken away reads whom to write to" do
    organizer = users(:organizer_user)
    sign_in organizer
    get organizer_request_path
    assert_redirected_to organizer_root_path

    organizer.event_organizer.update!(suspended_at: Time.current)
    get organizer_request_path
    assert_select "[data-organizer-request=removed] a[href='mailto:#{ApplicationMailer::CONTACT}']"
    assert_no_difference(-> { WaitlistSignup.count }) { ask }
  end

  test "five tries in ten minutes" do
    sign_in @user
    with_memory_rate_limit_store do
      5.times { ask(kind: "") }
      assert_response :unprocessable_content
      ask
      assert_redirected_to organizer_request_path
      assert_equal I18n.t("flash.alert.try_again_later"), flash[:alert]
    end
    assert_equal 0, WaitlistSignup.count
  end

  test "deleting the account deletes its request" do
    WaitlistSignup.create!(name: "Ana", email: @user.email_address)
    Accounts::Anonymize.call(user: @user)
    assert_equal 0, WaitlistSignup.count
  end

  private

  def sign_in(user)
    user.update!(password: "password123")
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end

  def ask(**fields)
    answers = { kind: "store", events_per_month: "3_5", players_per_event: "16_32", description: DESCRIPTION }
    post organizer_request_path, params: { organizer_request: answers.merge(fields) }
  end
end
