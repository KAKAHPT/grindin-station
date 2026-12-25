# frozen_string_literal: true

require "test_helper"

# The way into a private event, for its organizer and for the people invited (night of tests of 2026-12-25).
class PrivateEventPathTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  SIGN_UP = { name: "Nova Pessoa", email_address: "nova@example.com", password: "password123",
              password_confirmation: "password123" }.freeze

  test "a circuit's page does not name its final while the final is unlisted" do
    final = cup(name: "Final Segredo")
    circuit = Circuit.create!(name: "Circuito", event_organizer: event_organizers(:standard_organizer), ending: "final",
                              final_event: final, final_spots: 8)
    get circuit_path(circuit)
    assert_includes response.body, "Final Segredo"

    final.update!(unlisted: true)
    get circuit_path(circuit)
    assert_not_includes response.body, "Final Segredo"
  end

  test "the confirmation opened in the mail app leads back to the event, in the language of the sign-up" do
    event = cup(unlisted: true)
    get new_registration_path(locale: :pt, return_to: play_event_url(event.slug, locale: :pt))
    perform_enqueued_jobs { post registrations_path, params: { user: SIGN_UP } }
    link = ActionMailer::Base.deliveries.last.text_part.decoded[%r{http\S+/confirmations/\S+}]

    other = open_session
    other.get URI(link).request_uri
    assert_equal play_event_url(event.slug, locale: :pt), other.response.location
    assert_equal I18n.t("flash.notice.email_confirmed", locale: :pt), other.flash[:notice]
  end

  test "the confirmation never leads to another site" do
    user = User.create!(SIGN_UP.merge(needs_confirmation: true))
    get confirmation_path(user.generate_token_for(:email_confirmation), return_to: "https://example.org/t/x")

    assert_redirected_to root_url
  end

  test "signing up with an e-mail an organizer already added points to choosing the password" do
    post registrations_path, params: { user: SIGN_UP.merge(email_address: users(:player_one).email_address) }

    assert_response :unprocessable_entity
    assert_select "[data-email-taken] a[href=?]", new_password_path
  end

  { "rui@" => "email_wrong", "rui@example.com" => "name_needed", "" => "email_needed" }.each do |email, problem|
    test "adding a player by the e-mail #{email.inspect} with no name says what is missing" do
      enter(users(:organizer_user))
      event = cup
      assert_no_difference(["EventParticipant.count", "User.count"]) do
        post organizer_tournament_event_participants_path(event),
             params: { mode: "email", event_participant: { player_email: email, player_name: "", accepted_terms: "1" } }
      end

      assert_response :unprocessable_entity
      assert_includes css_select("body").text, I18n.t("organizer.roster.add.#{problem}")
    end
  end

  test "adding an e-mail with an account needs no name, and the notice speaks the organizer's language" do
    enter(users(:organizer_user))
    event = cup
    post organizer_tournament_event_participants_path(event, locale: :pt),
         params: { mode: "email",
                   event_participant: { player_email: users(:player_one).email_address.upcase, accepted_terms: "1" } }

    assert_equal "#{event.event_participants.sole.name} adicionado!", flash[:notice]
  end

  test "registration closed by the organizer is not said to be a tournament under way" do
    event = cup(state: :registration_closed)
    enter(users(:player_one))
    post tournament_event_participants_path(event), params: { event_participant: { accepted_terms: "1" } }

    assert_equal I18n.t("flash.alert.registration_shut"), flash[:alert]
  end

  private

  def cup(**attributes)
    Tournament.create!({ name: "Noite Privada", event_organizer: event_organizers(:standard_organizer),
                         state: :registration_open, start_time: 2.days.from_now,
                         end_time: 2.days.from_now + 8.hours }.merge(attributes))
  end

  def enter(user)
    post(session_path, params: { session: { email_address: user.email_address, password: "password123" } })
  end
end
