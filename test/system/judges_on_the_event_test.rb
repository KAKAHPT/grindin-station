# frozen_string_literal: true

require "application_system_test_case"

# A judge applies from the event page on a phone and the organizer accepts; nothing passes the screen's sides.
class JudgesOnTheEventTest < ApplicationSystemTestCase
  setup do
    @event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                     state: :registration_open)
    @event.update!(accepting_judges: true, judges_wanted: 2, judges_offer: "Judges play free at our next event.")
    @judge = User.create!(name: "Maximiliana Vasconcelos de Albuquerque", handle: "maxi", judge_since: Time.current,
                          email_address: "maxi@example.com", password: "password123", judge_kind: "community")
  end

  test "apply, sent, accepted, on the page" do
    use_phone_viewport(width: 360, height: 740)
    sign_in_as(@judge)
    visit play_event_path(@event.slug, locale: "pt")
    find("[data-judge-apply]").click
    within("dialog[open]") do
      fill_in "judge_application[message]", with: "Posso ficar o dia todo."
      click_button "Enviar candidatura"
    end
    assert_selector "[data-judge-offer=sent]", text: "Candidatura enviada"
    assert_fits

    JudgeApplications::Apply.call(event: @event, user: other_judge, message: "x" * 300)
    sign_out_and_in(users(:organizer_user))
    visit organizer_tournament_staff_index_path(@event, locale: "pt")
    assert_fits
    answers = page.evaluate_script(<<~JS)
      [...document.querySelectorAll(".ej-ask .ej-answers button")].slice(0, 2).map((b) => b.getBoundingClientRect().toJSON())
    JS
    assert_in_delta answers.first["width"], answers.last["width"], 1
    first("[data-judge-accept]").click
    assert_selector "[data-judge-application]", count: 1
    assert_equal 1, @event.event_staff.judges.count

    visit play_event_path(@event.slug)
    assert_selector "[data-event-judge]", count: 1
    assert_fits
  end

  test "the two questions show only once applications are on" do
    sign_in_as(users(:organizer_user))
    visit edit_organizer_tournament_path(@event)
    assert_field "tournament[judges_wanted]"
    find("[data-judge-fields] .switch").click
    assert_no_field "tournament[judges_wanted]"
  end

  private

  def other_judge
    User.create!(name: "Rui", handle: "rui-j", judge_since: Time.current, email_address: "rui-j@example.com",
                 password: "password123", judge_kind: "community", judge_country: "PT")
  end

  def sign_out_and_in(user)
    Capybara.reset_sessions!
    use_phone_viewport(width: 360, height: 740)
    sign_in_as(user)
  end

  def assert_fits
    wide = page.evaluate_script(<<~JS)
      [...document.querySelectorAll(".ej, .ej *, .ej-list *")].filter((e) => e.getBoundingClientRect().right > innerWidth).length
    JS
    assert_equal 0, wide
  end
end
