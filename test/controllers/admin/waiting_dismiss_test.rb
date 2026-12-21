# frozen_string_literal: true

require "test_helper"

module Admin
  # Owner on a phone, 2026-12-21: an organizer request nobody answers stayed on the admin Overview for ever. Each line
  # of Waiting for you has a × that puts it away for that admin; it comes back only when something newer waits. The
  # request itself stays on Admin → Organizers.
  class WaitingDismissTest < ActionDispatch::IntegrationTest
    include EuroCircuit

    setup do
      @admin = users(:admin_user)
      euro_sign_in @admin
      WaitlistSignup.create!(name: "Loja do Rui", email: "rui@example.com", created_at: 2.days.ago)
    end

    test "each line has a close x" do
      get admin_root_path

      assert_select "[data-waiting-row='organizers'] form[action='#{admin_waiting_dismissals_path}'] " \
                    "button.close-x[aria-label]"
    end

    test "the x puts the line away, out of the totals, and the request stays on Organizers" do
      post admin_waiting_dismissals_path, params: { kind: "organizers" }

      assert_redirected_to admin_root_path
      get admin_root_path

      assert_select "[data-waiting-row='organizers']", count: 0
      assert_select "[data-admin-waiting] [data-waiting-total]", count: 0
      assert_select "[data-admin-waiting-badge]", count: 0
      get admin_organizers_path

      assert_select "body", text: /Loja do Rui/
    end

    test "a newer request brings the line back" do
      post admin_waiting_dismissals_path, params: { kind: "organizers" }
      travel 1.minute do
        WaitlistSignup.create!(name: "Ana Events", email: "ana@example.com")
        get admin_root_path
      end

      assert_select "[data-waiting-row='organizers'] [data-waiting-count]", text: "2"
    end

    test "putting a line away is for that admin only" do
      post admin_waiting_dismissals_path, params: { kind: "organizers" }

      assert ActivityDismissal.exists?(user: @admin, key: "admin_waiting:organizers")
      assert(Admin::Waiting.new(user: users(:organizer_user)).rows.any? { |row| row.kind == :organizers })
    end

    test "an unknown kind is refused" do
      post admin_waiting_dismissals_path, params: { kind: "nope" }

      assert_response :not_found
      assert_equal 0, ActivityDismissal.count
    end

    test "a day later the organizer dashboard's clean-up keeps the admin's x" do
      post admin_waiting_dismissals_path, params: { kind: "organizers" }
      travel 3.days do
        ActivityDismissal.dismiss!(@admin, ActivityDismissal::ALL)
      end

      assert ActivityDismissal.exists?(user: @admin, key: "admin_waiting:organizers")
    end

    test "not for someone who is not a site admin" do
      delete session_path
      euro_sign_in users(:organizer_user)
      post admin_waiting_dismissals_path, params: { kind: "organizers" }

      assert_response :not_found
    end
  end
end
