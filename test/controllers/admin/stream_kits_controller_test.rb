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

    test "a request waits on the Overview and is answered by giving the kit, with its last day in the notice" do
      assert StreamKit::Request.new(@organizer).ask!
      get admin_root_path
      assert_select "[data-waiting-row=stream_kit_requests] [data-waiting-count]", "1"
      assert_select "[data-admin-badge]", text: "1"
      %w[en pt es].each do |locale|
        get admin_stream_kits_path(locale: locale)
        assert_select "[data-stream-request='#{@organizer.id}']", 1
        assert_no_match(/translation[ _]missing/i, response.body)
      end

      post admin_stream_kits_path, params: { event_organizer_id: @organizer.id, ends_on: "2099-03-31" }
      assert_nil @organizer.reload.stream_kit_asked_at
      get admin_stream_kits_path
      assert_select "[data-stream-request]", false
    end

    test "giving it again from an old page changes nothing, and a wrong or past date gives nothing" do
      StreamKit::Request.new(@organizer).ask!
      ["2027-02-31", Date.yesterday.iso8601].each do |date|
        post admin_stream_kits_path, params: { event_organizer_id: @organizer.id, ends_on: date }
        assert_equal I18n.t("stream_kit.admin.bad_date"), flash[:alert]
      end
      assert_equal 0, StreamKit::Kit.count
      assert @organizer.reload.stream_kit_asked_at

      ["2099-03-31", ""].each do |date|
        post admin_stream_kits_path, params: { event_organizer_id: @organizer.id, ends_on: date }
      end
      assert_equal Date.new(2099, 3, 31), StreamKit::Kit.sole.ends_on
      assert_equal 1, Notification.where(user: @organizer.user, kind: "stream_kit_given").count
    end

    test "an answer reaches a request sent after the page was read" do
      before = EventOrganizer.find(@organizer.id)
      StreamKit::Request.new(@organizer).ask!
      StreamKit::Request.new(before).close!
      assert_nil @organizer.reload.stream_kit_asked_at
    end

    test "not now answers a request once and tells the organizer" do
      StreamKit::Request.new(@organizer).ask!
      2.times { patch admin_decline_stream_kit_request_path(@organizer) }

      assert_equal ["stream_kit_declined"], Notification.where(user: @organizer.user).pluck(:kind)
      assert_equal 1, AuditEvent.where(action: "stream_kit_declined").count
      get admin_root_path
      assert_select "[data-waiting-row=stream_kit_requests]", false
    end

    test "a kit that works again is told, a new end date alone is not" do
      kit = stream_kit(revoked_at: 1.day.ago)
      patch admin_stream_kit_path(kit), params: { ends_on: "2099-03-31" }
      assert_not Notification.exists?(user: @organizer.user)
      patch admin_stream_kit_path(kit), params: { off: "false" }
      assert_equal ["stream_kit_given"], Notification.where(user: @organizer.user).pluck(:kind)

      kit.update!(ends_on: Date.yesterday)
      patch admin_stream_kit_path(kit), params: { ends_on: "2099-03-31" }
      assert_equal 2, Notification.where(user: @organizer.user, kind: "stream_kit_given").count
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
