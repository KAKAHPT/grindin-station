# frozen_string_literal: true

require "test_helper"

class TopbarEuroMenuTest < ActionDispatch::IntegrationTest
  include EuroStaff

  teardown { Features.settings = nil }

  def menu_links
    get my_events_path
    css_select(".topbar-me-card a").map { |link| link["href"].to_s.sub(/\?.*/, "") }
  end

  test "a player sees neither entry" do
    euro_sign_in users(:player_six)

    assert_not_includes menu_links, "/eurostaff"
    assert_not_includes menu_links, "/admin/euro"
  end

  test "a TO sees Eurostaff only" do
    euro_regional_to(users(:player_three))
    euro_sign_in users(:player_three)

    assert_includes menu_links, "/eurostaff"
    assert_not_includes menu_links, "/admin/euro"
    assert_select ".topbar-me-card a[data-eurostaff]", text: "Eurostaff"
  end

  test "a site admin sees both, as two separate entries" do
    euro_sign_in users(:admin_user)

    assert_includes menu_links, "/eurostaff"
    assert_includes menu_links, "/admin/euro"
    assert_select ".topbar-me-card a[data-admin-euro]", text: "Admin Euro"
  end

  test "with the module off nobody sees them" do
    euro_final_to(users(:player_one))
    Features.settings = Features.launch
    euro_sign_in users(:admin_user)

    assert_not_includes menu_links, "/eurostaff"
    assert_not_includes menu_links, "/admin/euro"
  end
end
