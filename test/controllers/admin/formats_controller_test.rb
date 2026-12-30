# frozen_string_literal: true

require "test_helper"

module Admin
  class FormatsControllerTest < ActionDispatch::IntegrationTest
    test "only a site admin opens it" do
      post session_path, params: { session: { email_address: users(:organizer_user).email_address,
                                              password: "password123" } }
      get admin_formats_path
      assert_response :not_found
      patch admin_format_path("casual"), params: { list: "metagame", on: true }
      assert_response :not_found
      assert_not FormatCounts.on?(:metagame, "casual")
    end

    test "a line per format, cEDH with no switch; a switch is kept and written in the audit" do
      sign_in_admin
      get admin_formats_path
      assert_select "tr[data-format]", 6
      assert_select "tr[data-format=multiplayer] form", 0
      assert_select "tr[data-format=multiplayer] td", text: "Always", count: 2
      assert_select "tr[data-format=casual] button[data-format-list=metagame][aria-checked=false]"
      assert_select "tr[data-format=casual] button[data-format-list=leaderboards][aria-checked=true]"

      assert_difference -> { AuditEvent.where(action: "format_counts_changed").count } do
        patch admin_format_path("casual"), params: { list: "metagame", on: true }
      end
      assert_redirected_to admin_formats_path
      follow_redirect!
      assert_select "tr[data-format=casual] button[data-format-list=metagame][aria-checked=true]"
    end

    test "cEDH, a 1v1 format and an unknown list are not found" do
      sign_in_admin
      [["multiplayer", "metagame"], ["legacy", "metagame"], ["casual", "feed"]].each do |play, list|
        patch admin_format_path(play), params: { list: list, on: false }
        assert_response :not_found
      end
    end

    private

    def sign_in_admin
      admin = users(:organizer_user)
      admin.update_columns(admin: true) # rubocop:disable Rails/SkipsModelValidations
      post session_path, params: { session: { email_address: admin.email_address, password: "password123" } }
    end
  end
end
