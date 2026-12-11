# frozen_string_literal: true

require "application_system_test_case"

# A person with two roles changes the role they act in from the select in Eurostaff's band.
class EurostaffSwitchTest < ApplicationSystemTestCase
  include EuroStaff

  test "picking the other role in the select switches at once" do
    user = users(:player_one)
    euro_final_to(user)
    euro_country_to(user, country: "ES")
    sign_in_as user

    visit eurostaff_root_path
    assert_selector "[data-euro-role]", text: "Country Host TO"

    find("[data-euro-acting] select").select("Country TO · Spain")

    assert_selector "[data-euro-role]", text: "Country TO · Spain"
    assert_empty page.driver.browser.logs.get(:browser).map(&:message).grep(/TypeError/)
  end
end
