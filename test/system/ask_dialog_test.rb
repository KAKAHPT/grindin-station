# frozen_string_literal: true

require "application_system_test_case"

# The site's own question in place of the browser's (app/javascript/ask.js), and the one switch.
class AskDialogTest < ApplicationSystemTestCase
  setup do
    @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                          state: :registration_open)
    sign_in_as users(:organizer_user)
  end

  test "the button says what it does, Escape and the way back do nothing, the answer does it" do
    use_phone_viewport
    visit edit_organizer_tournament_path(@tournament)
    click_button "Cancel event"
    dialog = page.document.find("dialog[data-ask]")
    assert_equal ["Go back", "Hold to cancel"], dialog.all("button").map(&:text)
    assert_text "Cancel #{@tournament.name}? The 4 registered players with an account are told"
    assert_operator page.evaluate_script("arguments[0].getBoundingClientRect().right", dialog), :<=, 390
    dialog.send_keys(:escape)
    assert_no_selector "dialog[data-ask]"

    dismiss_confirm { click_button "Cancel event" }
    # Let go too soon, or only tapped: nothing happens and the question stays.
    click_button "Cancel event"
    yes = page.document.find("dialog[data-ask] [data-ask-yes]")
    yes.click
    hold(yes, seconds: 0.6)
    sleep 1.2
    assert_selector "dialog[data-ask] [data-ask-yes]:not([data-held])"
    click_button "Go back"
    assert_not_predicate @tournament.reload, :canceled?
    accept_confirm { click_button "Cancel event" }
    assert_text "Canceled"
    assert_predicate @tournament.reload, :canceled?
  end

  test "a switch in a form turns with a press on its words and is saved" do
    use_phone_viewport
    visit account_path(section: "visibility")
    results = find("input.switch[name='user[show_results]']")
    assert_predicate results, :checked?
    find("label.switch-row", text: "Show my results").click
    assert_not_predicate results, :checked?
    find("[data-account-form] [type=submit]").click
    # The page looks the same before and after it is saved, so the wait is for the account itself.
    page.document.synchronize(5) { raise Capybara::ElementNotFound if users(:organizer_user).reload.show_results? }
    assert_selector "input.switch[name='user[show_results]']:not(:checked)"
  end
end
