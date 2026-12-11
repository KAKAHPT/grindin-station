# frozen_string_literal: true

require "test_helper"

module Admin
  module Euro
    # The site admins' full overview (waiting everywhere, figures, country by country) and the Activity page.
    class OversightTest < ActionDispatch::IntegrationTest
      include EuroStaff
      include EuroTickets

      setup do
        euro_final_to
        @spain = euro_country_to
        euro_seats(400)
        euro_pool("ES", 30)
        euro_pool("PT", 10)
        @entry = euro_finished(@spain, tickets: 3)
        euro_qualified(@entry, :player_two, place: 1)
        euro_give(@entry, :player_two, euro_placed(@entry)[1])
        post session_path, params: { session: { email_address: users(:admin_user).email_address,
                                                password: "password123" } }
      end

      test "the overview lists what waits in the whole circuit, each with who holds it" do
        get admin_euro_root_path

        assert_response :success
        assert_select "[data-euro-admin-waiting] li", count: 3
        assert_select "[data-euro-admin-waiting] li[data-kind='to_approve']", text: /1 ticket to approve/ do
          assert_select "[data-holder]", text: /Country Host TO/
        end
        assert_select "[data-euro-admin-waiting] li[data-kind='to_give']", text: /1 ticket to give/ do
          assert_select "[data-holder]", text: /#{Regexp.escape(@spain.user.name)}/
        end
        assert_select "[data-euro-admin-waiting] li[data-kind='not_paid']", text: /1 ticket not paid/
      end

      test "the overview has the circuit's figures and one row per country with tickets" do
        get admin_euro_root_path

        { seats: 400, pooled: 40, events: 1, qualified: 1, to_approve: 1, paid: 0, country_tos: 1, regional_tos: 0 }
          .each do |name, number|
          assert_select "[data-euro-admin-figures] [data-figure='#{name}'] b",
                        text: number.to_s
        end
        assert_select "tr[data-euro-country]", count: 2
        assert_select "tr[data-euro-country='ES']" do
          assert_select "[data-to]", text: /#{Regexp.escape(@spain.user.name)}/
          assert_select "[data-pool]", text: "30"
          assert_select "[data-in-events]", text: "3"
          assert_select "[data-free]", text: "27"
          assert_select "[data-events]", text: "1"
          assert_select "[data-qualified]", text: "1"
        end
        assert_select "tr[data-euro-country='PT'] [data-to]", text: /No country TO yet/
      end

      test "the Activity page lists the module's audit rows only, newest first, fifty a page" do
        Audit.record(:sign_in, actor: users(:player_six))
        get admin_euro_activity_path

        assert_response :success
        assert_select "[data-admin-euro-nav] a[aria-current='page']", text: "Activity"
        rows = AuditEvent.where("action LIKE 'euro\\_%'").count
        assert_operator rows, :>=, 2
        assert_select "tr[data-euro-activity]", count: rows
        assert_select "tr[data-euro-activity][data-action='sign_in']", count: 0
        assert_select "tr[data-euro-activity]:first-of-type[data-action='euro_ticket_given']"
      end

      test "Activity filters by type and searches by the person's name; an unknown type is ignored" do
        get admin_euro_activity_path(kind: "euro_ticket_approved")
        assert_select "tr[data-euro-activity]", count: 1
        assert_select "tr[data-euro-activity][data-action='euro_ticket_approved']"

        get admin_euro_activity_path(q: users(:player_two).name.upcase)
        assert_select "tr[data-euro-activity]", count: AuditEvent.where("action LIKE 'euro\\_%'")
          .where(actor_user: users(:player_two)).count
        get admin_euro_activity_path(q: "nobody-with-this-name")
        assert_select "tr[data-euro-activity]", count: 0
        assert_select "[data-euro-no-activity]"

        get admin_euro_activity_path(kind: "sign_in")
        assert_select "tr[data-euro-activity][data-action='sign_in']", count: 0
        assert_operator css_select("tr[data-euro-activity]").size, :>=, 2
      end

      test "Activity is the site admins' only, not found with the module off, and reads in three languages" do
        %w[en pt es].each do |locale|
          get admin_euro_activity_path(locale: locale)
          assert_response :success
          assert_no_match(/translation[ _]missing/i, response.body, locale)
          get admin_euro_root_path(locale: locale)
          assert_no_match(/translation[ _]missing/i, response.body, locale)
        end

        Features.settings = Features.launch
        get "/admin/euro/activity"
        assert_response :not_found
        Features.settings = nil

        reset!
        euro_sign_in users(:player_one)
        get "/admin/euro/activity"
        assert_response :not_found
      ensure
        Features.settings = nil
      end
    end
  end
end
