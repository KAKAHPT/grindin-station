# frozen_string_literal: true

require "application_system_test_case"

# The championship's pages on a phone: the site's phone patterns (tabs as a menu from the left, a "+" per table
# row), and nothing ever scrolls sideways. The organizers' pages matter most: they are worked on from a phone.
class EuroPhoneTest < ApplicationSystemTestCase
  include EuroTickets

  setup do
    euro_final_to(users(:player_one))
    spain = euro_country_to(users(:player_two), country: "ES")
    catalunya = euro_regional_to(users(:player_three), parent: spain)
    euro_seats(400)
    euro_pool("ES", 30)
    catalunya.update!(tickets: 10)
    euro_accepted(spain, tickets: 6)
    euro_qualified(euro_finished(catalunya, tickets: 3), :player_three)
    users(:player_one).update!(admin: true)
    use_phone_viewport
  end

  def assert_no_sideways(path)
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth"), "#{path} scrolls sideways"
  end

  test "the public page's tabs are the menu button, never the row of tabs" do
    visit euro_path

    assert_selector "[data-tabs-drawer-open]"
    assert_no_selector "nav.eu-tabs", visible: :visible
    find("[data-tabs-drawer-open]").click
    assert_selector "#tabs-drawer a", minimum: 6
    assert_no_sideways(euro_path)
  end

  test "no page of the organizers scrolls sideways" do
    sign_in_as(users(:player_one))

    [eurostaff_root_path, eurostaff_events_path, eurostaff_tickets_path, eurostaff_qualified_path, eurostaff_team_path,
     eurostaff_page_path, eurostaff_articles_path, admin_euro_root_path, admin_euro_roles_path,
     admin_euro_permissions_path, admin_euro_activity_path, eurostaff_organization_path,
     admin_euro_organization_path, admin_root_path].each do |path|
      visit path
      assert_selector "main"
      assert_no_sideways(path)
    end
  end

  test "Admin Euro's roles keep their details and Remove behind the row's +" do
    sign_in_as(users(:player_one))
    visit admin_euro_roles_path

    assert_no_selector "tr[data-admin-detail]", visible: :visible
    first("[data-admin-more]").click
    assert_selector "tr[data-admin-detail]", visible: :visible, count: 1
  end

  test "the activity shows when under who" do
    sign_in_as(users(:player_one))
    visit admin_euro_activity_path

    assert_selector "[data-activity-when]", visible: :visible, minimum: 1
  end
end
