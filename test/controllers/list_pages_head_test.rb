# frozen_string_literal: true

require "test_helper"

# Owner, 2026-12-27: no list page opens with the banner of cards any more, only its title.
class ListPagesHeadTest < ActionDispatch::IntegrationTest
  test "the list pages open with their title and no banner of cards" do
    [organizers_path, circuits_path, tournaments_path, leagues_path, events_path, upcoming_events_path,
     metagame_path].each do |path|
      get path

      assert_response :success
      assert_select "header[data-list-header] h1", 1, path
      assert_select "header[data-list-header] img", 0, path
    end
    assert_select "header[data-list-header] p", text: I18n.t("site_metagame.lead")
  end
end
