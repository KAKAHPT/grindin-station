# frozen_string_literal: true

require "application_system_test_case"

# Approving an organizer: the window with the e-mail written, changed or not before it goes.
class AdminWelcomeTest < ApplicationSystemTestCase
  include ActionMailer::TestHelper

  setup do
    users(:player_one).update!(country: "PT")
    @signup = WaitlistSignup.create!(name: "Player One", email: users(:player_one).email_address)
    sign_in_as users(:admin_user)
  end

  test "the text changes with the language until it is edited, and goes as it was left" do
    visit admin_organizers_path
    within("tr[data-signup='#{@signup.id}']") { click_button "Approve" }

    within("dialog[open]") do
      assert_field "text", with: text_in(:pt)
      select "Español", from: "language"
      assert_field "text", with: text_in(:es)
      select "English", from: "language"
      assert_field "text", with: text_in(:en)
      fill_in "text", with: "Hi Ana,\n\nWelcome aboard."
      select "Português", from: "language"
      assert_field "text", with: "Hi Ana,\n\nWelcome aboard."
      perform_enqueued_jobs { click_button("Approve and send e-mail") && wait_for_approval }
    end

    assert_selector "#notices", text: @signup.email
    assert_no_selector "dialog[open]"
    assert_match(/\AHi Ana,\n\nWelcome aboard\./, ActionMailer::Base.deliveries.last.text_part.decoded.delete("\r"))
  end

  test "Cancel approves nobody; on a phone the window opens from the row's details and fits" do
    users(:player_one).update!(email_address: "associacaojogadoresmagiclisboa@organizacaoexemplo.pt")
    @signup.update!(email: users(:player_one).email_address)
    use_phone_viewport
    visit admin_organizers_path
    find("tr[data-signup='#{@signup.id}'] [data-action*='row-expander']").click
    find("tr[data-admin-detail] button", text: "Approve", visible: :visible, exact_text: true).click

    assert_selector "dialog[open] textarea"
    out = evaluate_script(<<~JS)
      (() => { const box = document.querySelector("dialog[open]").getBoundingClientRect()
               const inside = [...document.querySelectorAll("dialog[open] *")]
                 .every((part) => part.getBoundingClientRect().right <= box.right)
               return !inside || box.left < 0 || box.right > innerWidth || box.top < 0 || box.bottom > innerHeight })()
    JS
    assert_not out, "the whole window is on the screen, with a long address too"
    assert_equal "H3", evaluate_script("document.activeElement.tagName"), "no keyboard before it is asked for"

    fill_in "text", with: "Half written"
    sideways = { width: 844, height: 390, deviceScaleFactor: 1, mobile: true }
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", **sideways)
    assert_selector "dialog[open] textarea", visible: :visible
    assert_field "text", with: "Half written"
    within("dialog[open]") { click_button "Cancel" }
    assert_no_selector "dialog[open]"
    assert_predicate @signup.reload, :pending?
  end

  private

  def text_in(language) = I18n.with_locale(language) { OrganizersMailer.approved_text(users(:player_one)) }

  def wait_for_approval
    assert_no_selector "dialog[open]"
    @signup.reload.approved_at
  end
end
