# frozen_string_literal: true

require "test_helper"

module Admin
  # Owner's option A (2026-12-16): the admin pages in a glass menu at the side, in groups (Requests, Site, System),
  # with what waits beside its page in the colour of the Overview's dots; the phone menu has the same groups and
  # counts, and its button shows how much waits in all.
  class AdminMenuTest < ActionDispatch::IntegrationTest
    include EuroCircuit

    setup { euro_sign_in users(:admin_user) }

    test "the side menu lists every page in its group, the open one marked" do
      get admin_accounts_path

      assert_select "[data-admin-sidebar]" do
        assert_select "a[href='#{admin_root_path}']", text: /Overview/
        assert_select "[data-admin-group=requests]", text: /Requests/ do
          assert_select "a[href='#{admin_organizers_path}']", text: /Organizers/
          assert_select "a[href='#{admin_judges_path}']", text: /Judges/
        end
        assert_select "[data-admin-group=site]", text: /Site/ do
          assert_select "a[href='#{admin_events_path}']"
          assert_select "a[href='#{admin_accounts_path}'][aria-current=page]", text: /Accounts/
        end
        assert_select "[data-admin-group=system]", text: /System/ do
          assert_select "a[href='#{admin_audit_path}']"
          assert_select "a[href='#{admin_errors_path}']"
          assert_select "a[href='#{admin_modules_path}']"
        end
        assert_select "a[aria-current=page]", count: 1
        assert_select "a svg", minimum: 10
      end
    end

    test "what waits shows beside its page in its colour, and the total beside Overview" do
      WaitlistSignup.create!(name: "Loja do Rui", email: "rui@example.com")
      WaitlistSignup.create!(name: "Ana Events", email: "ana@example.com")
      JudgeRequest.create!(user: users(:player_one), kind: "community", reference: "Ana, ana@x.pt",
                           experience: "x" * 40, country: "PT", languages: "Português", accepted_conduct: true)
      ErrorEvent.create!(fingerprint: "abc", error_class: "RuntimeError", message: "boom", source: "request")
      get admin_modules_path

      assert_select "[data-admin-sidebar]" do
        assert_select "a[href='#{admin_organizers_path}'] [data-admin-badge=organizers]", text: "2"
        assert_select "a[href='#{admin_judges_path}'] [data-admin-badge=judges]", text: "1"
        assert_select "a[href='#{admin_root_path}'] [data-admin-badge=total]", text: "3"
        assert_select "a[href='#{admin_errors_path}'] [data-admin-badge=errors]", text: "1"
        assert_select "a[href='#{admin_accounts_path}'] [data-admin-badge]", count: 0
      end
    end

    test "with nothing waiting no page has a count" do
      get admin_root_path

      assert_select "[data-admin-badge]", count: 0
      assert_select "[data-admin-waiting-badge]", count: 0
    end

    test "the phone menu has the same groups and counts, and the total beside its button" do
      WaitlistSignup.create!(name: "Loja do Rui", email: "rui@example.com")
      get admin_events_path

      assert_select ".tabs-drawer-links" do
        assert_select "[data-tabs-group]", text: "Requests"
        assert_select "[data-tabs-group]", text: "Site"
        assert_select "[data-tabs-group]", text: "System"
        assert_select "a[href='#{admin_organizers_path}'] .tab-badge[data-admin-badge=organizers]", text: "1"
      end
      assert_select ".tabs-drawer-bar [data-admin-waiting-badge]", text: "1"
    end

    test "a paused module's page is not in either menu" do
      Features.switch!(:circuits, false)
      get admin_root_path

      assert_select "a[href='#{admin_circuits_path}']", count: 0
    end
  end
end
