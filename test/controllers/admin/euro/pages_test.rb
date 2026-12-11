# frozen_string_literal: true

require "test_helper"

module Admin
  module Euro
    class PagesTest < ActionDispatch::IntegrationTest
      include EuroStaff

      PAGES = %w[/admin/euro /admin/euro/permissions /admin/euro/roles].freeze

      teardown { Features.settings = nil }

      def sign_in(user)
        post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
      end

      test "only site admins open Admin Euro: a visitor, a player and the Final TO get not found" do
        euro_final_to(users(:player_one))

        [nil, users(:player_six), users(:player_one)].each do |user|
          reset!
          sign_in(user) if user
          PAGES.each do |page|
            get page
            assert_response :not_found, "#{page} for #{user&.name || 'a visitor'}"
          end
        end
      end

      test "with the module off the pages are not found for the admin too, and the admin nav has no Euro tab" do
        sign_in users(:admin_user)
        get "/admin"
        assert_select "[data-admin-tabs] a[href^='/admin/euro']"

        Features.settings = Features.launch
        PAGES.each do |page|
          get page
          assert_response :not_found, page
        end
        get "/admin"
        assert_select "a[href^='/admin/euro']", count: 0
      end

      test "the three pages open in the three languages" do
        euro_final_to(users(:player_one))
        euro_country_to(users(:player_two))
        ::Euro::Championship.current.update!(city: "Roma", country: "IT", seats: 400,
                                             starts_on: Date.new(2028, 6, 3), ends_on: Date.new(2028, 6, 4))
        sign_in users(:admin_user)

        %w[en pt es].each do |locale|
          PAGES.each do |page|
            get page, params: { locale: locale }
            assert_response :success
            assert_no_match(/translation[ _]missing/i, response.body, "#{page} #{locale}")
          end
        end
      end

      test "the permissions page lists the seven switches and flips one, audited" do
        sign_in users(:admin_user)
        get admin_euro_permissions_path

        ::Euro::Permissions::DEFAULTS.each_key { |key| assert_select "tr[data-permission='#{key}']", count: 1 }
        assert_select "tr[data-permission='final_to_changes_seats'][data-on='false']"

        patch admin_euro_permission_path(:final_to_changes_seats), params: { on: "true" }

        assert_redirected_to admin_euro_permissions_path
        assert ::Euro::Permissions.on?(:final_to_changes_seats)
        audit = AuditEvent.recent.first
        assert_equal ["euro_permission_changed", "final_to_changes_seats", true],
                     [audit.action, audit.data["permission"], audit.data["on"]]

        patch admin_euro_permission_path(:import_events), params: { on: "true" }
        assert_response :not_found
      end

      test "a role is given by e-mail or handle and shows in the list" do
        euro_organizer(users(:player_two))
        sign_in users(:admin_user)

        post admin_euro_roles_path, params: { role: { account: "player1@example.com", role: "final_to" } }
        post admin_euro_roles_path, params: { role: { account: "@player-two", role: "country_to", country: "ES" } }

        assert_redirected_to admin_euro_roles_path
        assert_equal %w[final_to country_to], ::Euro::Role.active.order(:created_at).map(&:role)
        get admin_euro_roles_path
        assert_select "tr[data-role-id]", count: 2
        assert_select "tr[data-role-id]", text: /Player Two/
      end

      test "a refused role says why and creates nothing" do
        euro_country_to(users(:player_two), country: "ES")
        euro_organizer(users(:player_four))
        sign_in users(:admin_user)

        assert_no_difference -> { ::Euro::Role.count } do
          post admin_euro_roles_path,
               params: { role: { account: "player4@example.com", role: "country_to", country: "ES" } }
          assert_response :unprocessable_content
          assert_select "[data-role-errors]", text: /already has a country TO/

          post admin_euro_roles_path, params: { role: { account: "nobody@example.com", role: "final_to" } }
          assert_response :unprocessable_content
          assert_select "[data-role-errors]", text: /No account/
        end
      end

      test "a role is removed, a country TO with regional TOs is not" do
        spain = euro_country_to(users(:player_two))
        regional = euro_regional_to(users(:player_three), parent: spain)
        sign_in users(:admin_user)

        delete admin_euro_role_path(spain)
        assert_redirected_to admin_euro_roles_path
        assert_nil spain.reload.removed_at
        assert_match(/regional/, flash[:alert])

        delete admin_euro_role_path(regional)
        delete admin_euro_role_path(spain)
        assert_not_nil spain.reload.removed_at
      end
    end
  end
end
