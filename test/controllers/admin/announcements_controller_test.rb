# frozen_string_literal: true

require "test_helper"

module Admin
  # Admin → Notices (owner, 2026-12-26): under the bell, or a strip at the top of the site.
  class AnnouncementsControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
    setup { sign_in users(:admin_user) }

    test "the page has the form with how many each choice reaches, and its place in the menu" do
      get admin_announcements_path

      assert_response :success
      assert_select "[data-admin-sidebar] a[aria-current=page][href='#{admin_announcements_path}']"
      assert_select "form[data-announcement-form]" do
        assert_select "input[type=radio][name='announcement[place]']", 2
        assert_select "input[type=radio][name='announcement[audience]']", 3
        assert_select "input[type=radio][name='announcement[kind]']", 3
      end
      counts = JSON.parse(css_select("form[data-announcement-form]").first["data-announcement-form-buttons-value"])
      assert_equal %w[everyone organizer organizers players], counts.keys.sort
      assert_match(/\b#{Announcement.recipients('organizers').count}\b/, counts["organizers"]["bell"])
    end

    test "a strip shows at the top of the site from now on and is audited" do
      assert_no_difference -> { Notification.count } do
        assert_difference -> { AuditEvent.where(action: "announcement_sent").count }, 1 do
          post admin_announcements_path, params: { announcement: strip }
        end
      end

      assert_redirected_to admin_announcements_path
      assert_equal users(:admin_user), Announcement.last.sent_by
      follow_redirect!
      assert_select "[data-site-notice='#{Announcement.last.id}'].site-notice-warn", text: /The site will be down/
    end

    test "a bell notice reaches exactly the people chosen, once each" do
      people = Announcement.recipients("organizers").ids

      assert_difference -> { Notification.where(kind: "announcement").count }, people.size do
        post admin_announcements_path, params: { announcement: bell }
      end

      assert_equal people.sort, Notification.where(kind: "announcement").pluck(:user_id).sort
      assert_equal people.size, Announcement.last.recipients_count
      assert_nil Announcement.last.ends_at
    end

    test "a bell notice for one organizer rings only theirs, and the list and the audit name them" do
      EventOrganizer.create!(user: users(:player_two), name: "Coimbra Cup")
      one = users(:player_two)

      assert_difference -> { Notification.where(kind: "announcement").count }, 1 do
        post admin_announcements_path, params: { announcement: bell.merge(recipient_id: one.id) }
      end

      assert_equal [one.id], Notification.where(kind: "announcement").pluck(:user_id)
      assert_equal "Coimbra Cup", AuditEvent.where(action: "announcement_sent").last.data["organizer"]
      follow_redirect!
      assert_select "[data-announcement='#{Announcement.last.id}']", text: /Bell · Coimbra Cup/
    end

    test "an organizer who lost access meanwhile gets nothing, and nobody else does" do
      one = EventOrganizer.create!(user: users(:player_two), suspended_at: Time.current).user

      assert_no_difference [-> { Announcement.count }, -> { Notification.count }] do
        post admin_announcements_path, params: { announcement: bell.merge(recipient_id: one.id) }
      end
      assert_response :unprocessable_content
      assert_select "[role=alert]", text: /organizer/i
    end

    test "the list of organizers has those with access, by name" do
      EventOrganizer.create!(user: users(:player_two), name: "Coimbra Cup")
      EventOrganizer.create!(user: users(:player_one), name: "Away Cup", suspended_at: Time.current)
      get admin_announcements_path

      names = css_select("select[name='announcement[recipient_id]'] option").map { |option| option.text.strip }
      assert_equal "All organizers", names.first
      assert(names.any? { |name| name.start_with?("Coimbra Cup") })
      assert(names.none? { |name| name.start_with?("Away Cup") })
    end

    test "the same form sent twice is one notice" do
      sent = bell.merge(id: SecureRandom.uuid)
      post admin_announcements_path, params: { announcement: sent }

      assert_no_difference [-> { Announcement.count }, -> { Notification.count }] do
        post admin_announcements_path, params: { announcement: sent }
      end
      assert_redirected_to admin_announcements_path
    end

    test "a notice that cannot go keeps what was written and says why" do
      assert_no_difference [-> { Announcement.count }, -> { Notification.count }] do
        post admin_announcements_path, params: { announcement: strip.merge(body_en: "", body_pt: "O site para") }
      end

      assert_response :unprocessable_content
      assert_select "form[data-announcement-form] [role=alert] li", 1
      assert_select "textarea[name='announcement[body_pt]']", text: /O site para/
    end

    test "a strip is taken down before its end, a finished one has no button" do
      post admin_announcements_path, params: { announcement: strip }
      notice = Announcement.last
      get admin_announcements_path
      assert_select "[data-announcement='#{notice.id}'] form[action='#{take_down_admin_announcement_path(notice)}']"

      assert_difference -> { AuditEvent.where(action: "announcement_taken_down").count }, 1 do
        2.times { patch take_down_admin_announcement_path(notice) }
      end
      follow_redirect!
      assert_select "[data-site-notice]", 0
      assert_select "[data-announcement='#{notice.id}'] form", 0
    end

    test "a strip taken down before it starts says so, not hours that run backwards" do
      notice = Announcement.create!(place: "top", audience: "everyone", kind: "warn", body_en: "Later",
                                    starts_at: 1.day.from_now, ends_at: 2.days.from_now)
      patch take_down_admin_announcement_path(notice)
      get admin_announcements_path

      assert_select "[data-announcement='#{notice.id}']", text: /Taken down before it showed/
    end

    test "the page is written in three languages" do
      post admin_announcements_path, params: { announcement: strip }
      %w[en pt es].each do |locale|
        get admin_announcements_path(locale: locale)
        assert_response :success
        assert_no_match(/translation missing/i, response.body)
      end
    end

    test "non-admins get 404" do
      sign_in users(:player_one)

      get admin_announcements_path
      assert_response :not_found
      assert_no_difference -> { Announcement.count } do
        post admin_announcements_path, params: { announcement: bell }
      end
      assert_response :not_found
    end

    private

    def strip
      { place: "top", audience: "everyone", kind: "warn", body_en: "The site will be down today, from 23:00 to 23:20.",
        starts_at: 1.minute.ago.strftime("%Y-%m-%dT%H:%M"), ends_at: 2.hours.from_now.strftime("%Y-%m-%dT%H:%M") }
    end

    # The strip's fields travel with the form even when hidden: they mean nothing here.
    def bell = strip.merge(place: "bell", audience: "organizers", body_en: "Leagues have tables of three.")

    def sign_in(user)
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end
  end
end
