# frozen_string_literal: true

require "test_helper"

module Admin
  # Owner, 2026-12-24: the normal state of a row is a plain grey word; a box, a dot or a colour is for what is not.
  class PlainStatesTest < ActionDispatch::IntegrationTest
    BOX = "span[class*='bg-']"

    setup do
      post session_path, params: { session: { email_address: users(:admin_user).email_address,
                                              password: "password123" } }
    end

    teardown { Features.settings = nil }

    test "modules: On is a word, Off keeps its box; a name that says it all has no description" do
      Features.settings = Features.settings.merge(leagues: false)
      get admin_modules_path

      assert_select "tr[data-module=circuits] td:nth-child(2) span.text-muted", text: "On"
      assert_select "tr[data-module=circuits] td:nth-child(2) #{BOX}", 0
      assert_select "tr[data-module=leagues] td:nth-child(2) #{BOX}", text: "Off"
      assert_select "tr[data-module=circuits] td:first-child span", 1
      assert_select "tr[data-module=teams] td:first-child span", text: "Teams on accounts and profiles"
    end

    test "reported posts: Visible is a word, Hidden keeps its box" do
      event = events(:standard_tournament)
      shown = Post.create!(user: users(:player_one), event: event, kind: "result", body: "Great day")
      hidden = Post.create!(user: users(:player_two), event: event, kind: "result", body: "Great weekend")
      shown.update_columns(reports_count: 1) # rubocop:disable Rails/SkipsModelValidations
      hidden.update_columns(reports_count: 3, hidden: true) # rubocop:disable Rails/SkipsModelValidations
      get admin_feed_path

      assert_select "[data-reported-post='#{shown.id}'] span.text-muted", text: "Visible"
      assert_select "[data-reported-post='#{shown.id}'] td #{BOX}", 0
      assert_select "[data-reported-post='#{hidden.id}'] #{BOX}", text: "Hidden"
    end

    test "organizer requests: Approved is a word, Declined keeps its box" do
      WaitlistSignup.create!(name: "Yes", email: "yes@example.com", approved_at: Time.current)
      WaitlistSignup.create!(name: "No", email: "no@example.com", declined_at: Time.current)
      get admin_organizers_path(filter: "approved")
      assert_select "[data-signup] span.text-muted", text: /Approved/
      assert_select "[data-signup] #{BOX}", 0

      get admin_organizers_path(filter: "declined")
      assert_select "[data-signup] #{BOX}", text: /Declined/
    end

    test "audit actions have no dot, and only a failure is red" do
      Audit.record("staff_added", actor: users(:admin_user))
      Audit.record("sign_in_failed", actor: nil)
      get admin_audit_path

      assert_select ".ctable .rounded-full", 0
      assert_select "td span.text-muted", text: "staff_added"
      assert_select "td span.text-danger", text: "sign_in_failed"
    end

    test "Euro permissions open with the permissions, not with a card about the module" do
      get admin_euro_permissions_path
      assert_select "section.card", 1
      assert_select "section[data-euro-permissions]", 1
    end
  end
end
