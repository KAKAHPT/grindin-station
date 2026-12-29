# frozen_string_literal: true

require "test_helper"

class WaitlistSignupsControllerTest < ActionDispatch::IntegrationTest
  include RateLimitStore

  DESCRIPTION = "Store in Lisbon, cEDH on Fridays, about 24 players each time."

  test "a waiting-list signup is stored and answered in place" do
    assert_difference -> { WaitlistSignup.count }, 1 do
      post waitlist_signups_path, params: { waitlist_signup: answers(name: "Ana", email: "Ana@Example.com ") },
                                  as: :turbo_stream
    end

    assert_response :success
    assert_includes response.body, %(target="waitlist")
    assert_includes response.body, "<strong>You&#39;re on the list.</strong> We will get in touch."
    signup = WaitlistSignup.last
    assert_equal "ana@example.com", signup.email
    assert_equal %w[store 3_5 16_32], [signup.kind, signup.events_per_month, signup.players_per_event]
    assert_equal DESCRIPTION, signup.description
  end

  test "a request without the answers or with a short description is refused in place" do
    bad_answers = [{ kind: "" }, { events_per_month: "weekly" }, { players_per_event: nil },
                   { description: "Hi, I run events." }]
    bad_answers.each do |bad|
      assert_no_difference -> { WaitlistSignup.count } do
        post waitlist_signups_path, params: { waitlist_signup: answers(name: "Ana", email: "ana@example.com", **bad) },
                                    as: :turbo_stream
      end
      assert_response :unprocessable_content
      assert_includes response.body, "Check your name, e-mail and answers"
    end
  end

  # Each question is said inside its field; its label stays for who listens to the page.
  test "the form asks the three questions and for a description, inside the fields" do
    get root_path
    assert_select "#waitlist .lp-wl-t", 0
    assert_select "#waitlist label:not(.sr-only)", 0
    { kind: "What are you?", events_per_month: "Tournaments per month",
      players_per_event: "Players per tournament" }.each do |field, question|
      assert_select "#waitlist label[for='waitlist_signup_#{field}']", text: question
      assert_select "#waitlist select[name='waitlist_signup[#{field}]'] option[value='']", text: question
    end
    assert_select "#waitlist label[for='waitlist_signup_description']",
                  text: "Tell us about you (30 characters or more)"
    assert_select "#waitlist textarea[placeholder*='30 characters or more']"
    assert_select "#waitlist form .lp-wl-m[data-privacy-notice]", 1
    assert_select "#waitlist input[type=submit][value='Join the waiting list']"
    assert_select "#waitlist select[name='waitlist_signup[kind]'] option[value='independent_to']"
    assert_select "#waitlist select[name='waitlist_signup[events_per_month]'] option[value='6_10']"
    assert_select "#waitlist select[name='waitlist_signup[players_per_event]'] option[value='up_to_16']"
    assert_select "#waitlist textarea[name='waitlist_signup[description]'][minlength='30'][maxlength='1000'][required]"
  end

  # The question leaves the field once it is answered, so the answer says what it counts.
  test "the answers say what they count, in the three languages" do
    { "en" => ["3–5 per month", "16–32 players"], "pt" => ["3–5 por mês", "16–32 jogadores"],
      "es" => ["3–5 al mes", "16–32 jugadores"] }.each do |locale, (events, players)|
      get root_path(locale: locale)
      assert_select "select[name='waitlist_signup[events_per_month]'] option[value='3_5']", text: events
      assert_select "select[name='waitlist_signup[players_per_event]'] option[value='16_32']", text: players
    end
  end

  test "a known e-mail gets the same answer and no second row" do
    WaitlistSignup.create!(name: "Ana", email: "ana@example.com")

    assert_no_difference -> { WaitlistSignup.count } do
      post waitlist_signups_path, params: { waitlist_signup: answers(name: "Other", email: "ANA@example.com") },
                                  as: :turbo_stream
    end

    assert_response :success
    assert_includes response.body, "You&#39;re on the list"
  end

  test "an invalid e-mail is refused in place" do
    assert_no_difference -> { WaitlistSignup.count } do
      post waitlist_signups_path, params: { waitlist_signup: answers(name: "Ana", email: "not-an-email") },
                                  as: :turbo_stream
    end

    assert_response :unprocessable_content
    assert_includes response.body, "Check your name, e-mail and answers"
  end

  test "without Turbo the signup redirects back to the landing with a notice" do
    post waitlist_signups_path, params: { waitlist_signup: answers(name: "Ana", email: "ana@example.com") }

    assert_redirected_to root_path(anchor: "waitlist")
    assert_equal "You're on the list. One more step: create an account with this same e-mail, so we can approve you.",
                 flash[:notice]
  end

  test "the waiting list allows five signups per address in ten minutes" do
    with_memory_rate_limit_store do
      5.times do |index|
        post waitlist_signups_path,
             params: { waitlist_signup: answers(name: "N#{index}", email: "n#{index}@example.com") }, as: :turbo_stream
        assert_response :success
      end

      post waitlist_signups_path, params: { waitlist_signup: answers(name: "N", email: "n@example.com") },
                                  as: :turbo_stream
      assert_response :too_many_requests
      assert_includes response.body, "Too many tries."

      post waitlist_signups_path, params: { waitlist_signup: answers(name: "N", email: "n@example.com") }
      assert_redirected_to root_path(anchor: "waitlist")
      assert_equal "Too many tries. Try again in a few minutes.", flash[:alert]
    end
    assert_equal 5, WaitlistSignup.count
  end

  private

  def answers(**fields)
    { kind: "store", events_per_month: "3_5", players_per_event: "16_32", description: DESCRIPTION }.merge(fields)
  end
end
