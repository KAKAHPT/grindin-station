# frozen_string_literal: true

require "test_helper"

# Owner, 2026-12-07: /organizers opens with the same short banner as Events, My events and Circuits.
class OrganizersBannerTest < ActionDispatch::IntegrationTest
  test "organizers open with the short list banner, without the Upcoming and Past switch" do
    get organizers_path

    assert_response :success
    assert_select "header.evb[data-list-header] h1", text: "Organizers"
    assert_select "header.evb .evb-lead", 0 # only the title (owner, 2026-12-25)
    assert_select "header.evb [data-list-filter]", 0
  end
end
