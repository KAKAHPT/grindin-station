# frozen_string_literal: true

require "test_helper"

module Admin
  class StreamKitsControllerTest < ActionDispatch::IntegrationTest
    include StreamKitTestHelper

    setup do
      @admin = User.create!(name: "Admin Two", email_address: "admin-two@example.com", password: "password123")
      @admin.update_columns(admin: true) # rubocop:disable Rails/SkipsModelValidations
      @organizer = event_organizers(:standard_organizer)
      post session_path, params: { session: { email_address: @admin.email_address, password: "password123" } }
    end

    test "give the kit, change its end, take it away and give it back" do
      post admin_stream_kits_path, params: { event_organizer_id: @organizer.id, ends_on: "" }
      kit = StreamKit::Kit.sole
      assert_equal [nil, @admin], [kit.ends_on, kit.granted_by]
      assert_equal ["stream_kit_given"], Notification.where(user: @organizer.user).pluck(:kind)

      patch admin_stream_kit_path(kit), params: { ends_on: "2027-03-31" }
      assert_equal Date.new(2027, 3, 31), kit.reload.ends_on
      patch admin_stream_kit_path(kit), params: { off: "true" }
      assert_not kit.reload.usable?
      patch admin_stream_kit_path(kit), params: { off: "false" }
      assert_predicate kit.reload, :active?
      assert_equal 4, AuditEvent.where(action: %w[stream_kit_given stream_kit_changed]).count
    end

    test "a date that does not exist changes nothing" do
      kit = stream_kit(ends_on: Date.new(2027, 1, 31))
      patch admin_stream_kit_path(kit), params: { ends_on: "2027-02-31" }

      assert_redirected_to admin_stream_kits_path
      assert_equal Date.new(2027, 1, 31), kit.reload.ends_on
    end

    test "a report waits on the Overview until it is solved, and is shown only as text" do
      kit = stream_kit
      report = StreamKit::Report.create!(kit: kit, user: @organizer.user, kind: "graphics",
                                         body: "<script>alert(1)</script>")
      get admin_root_path
      assert_select "[data-waiting-row=stream_kit] [data-waiting-count]", "1"
      %w[en pt es].each do |locale|
        get admin_stream_kits_path(locale: locale)
        assert_select "[data-stream-report]", 1
        assert_no_match(/<script>alert|translation[ _]missing/i, response.body)
      end

      patch admin_stream_kit_report_path(report)
      assert_equal @admin, report.reload.solved_by
      get admin_root_path
      assert_select "[data-waiting-row=stream_kit]", false
    end
  end
end
