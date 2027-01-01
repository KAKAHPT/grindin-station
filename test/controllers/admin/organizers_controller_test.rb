# frozen_string_literal: true

require "test_helper"

module Admin
  class OrganizersControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
    setup do
      @with_account = WaitlistSignup.create!(name: "Player One", email: users(:player_one).email_address)
      @without_account = WaitlistSignup.create!(name: "Nobody Yet", email: "nobody@example.com")
      sign_in users(:admin_user)
    end

    test "pending signups show name, e-mail, date and whether an account exists" do
      get admin_organizers_path

      assert_response :success
      assert_select "tr[data-signup='#{@with_account.id}']", text: /Player One.*#{Regexp.escape(@with_account.email)}/m
      assert_select "tr[data-signup='#{@with_account.id}'] button", text: I18n.t("admin.organizers.approve")
      assert_select "tr[data-signup='#{@without_account.id}']", text: /#{I18n.t('admin.organizers.no_account')}/
      assert_select "tr[data-signup='#{@without_account.id}'] button", text: I18n.t("admin.organizers.approve"),
                                                                       count: 0
      assert_select "tr[data-signup='#{@without_account.id}'] button", text: I18n.t("admin.organizers.decline")
    end

    test "each request shows its answers and description under its row, on phones and computers" do
      @with_account.update!(kind: "community", events_per_month: "6_10", players_per_event: "32_64",
                            description: "We run the Porto cEDH group\nand want monthly events.")

      get admin_organizers_path

      assert_select "tr[data-signup-about]", 4
      assert_select "tr.hidden.sm\\:table-row[data-signup-about] td[colspan='5']", 2
      assert_select "tr.sm\\:hidden[data-signup-about] td[colspan='3']", 2
      assert_select "tr[data-signup='#{@with_account.id}'] + tr[data-signup-about]" do
        assert_select "[data-signup-description]", text: /We run the Porto cEDH group\s+and want monthly events\./
        assert_select "*", text: /Community or group/
        assert_select "*", text: /6–10/
        assert_select "*", text: /32–64/
      end
      assert_select "tr[data-signup='#{@without_account.id}'] + tr[data-signup-about] [data-signup-no-details]",
                    text: I18n.t("admin.organizers.no_details")
    end

    test "names keep one line and are cut when very long; e-mails are never broken mid-word" do
      EventOrganizer.find_or_create_by!(user: users(:player_one))

      get admin_organizers_path

      assert_select "tr[data-signup] span.truncate[data-signup-name][title='Player One']", text: "Player One"
      assert_select "[data-organizer] [data-organizer-name]", text: users(:player_one).name
      assert_select "[data-admin-signups] td.break-all", 0
    end

    test "approving a signup with an account creates the organizer, stamps, audits and e-mails" do
      user = users(:player_one)

      assert_emails 1 do
        assert_difference -> { EventOrganizer.count }, 1 do
          patch approve_admin_organizer_path(@with_account)
        end
      end

      assert_redirected_to admin_organizers_path
      @with_account.reload
      assert_not_nil @with_account.approved_at
      assert_equal users(:admin_user), @with_account.approved_by
      assert_predicate user.reload.event_organizer, :present?
      assert_equal ["organizer_approved"], user.notifications.pluck(:kind)
      audit = AuditEvent.recent.first
      assert_equal ["organizer_approved", users(:admin_user), user], [audit.action, audit.actor_user, audit.subject]
      mail = ActionMailer::Base.deliveries.last
      assert_equal [user.email_address], mail.to
      assert_includes mail.text_part.body.to_s, "/organizer"

      get admin_organizers_path(filter: "approved")

      assert_select "tr[data-signup='#{@with_account.id}']"
      get admin_organizers_path

      assert_select "tr[data-signup='#{@with_account.id}']", count: 0
    end

    test "Approve opens a window with the e-mail already written, in the language of the account's country" do
      { "PT" => "pt", "BR" => "pt", "MX" => "es", "DE" => "en", nil => "en" }.each do |country, language|
        users(:player_one).update!(country: country)
        get admin_organizers_path

        form = "form[data-welcome][action='#{approve_admin_organizer_path(@with_account)}']"
        assert_select "[data-admin-signups] #{form}", 1
        assert_select "table form[data-welcome]", 0, "never inside a row that hides on another screen"
        assert_select "tr[data-signup='#{@with_account.id}'] button", text: "Approve"
        assert_select form do
          assert_select "textarea[name=text][required][maxlength='2000']",
                        text: I18n.with_locale(language) { OrganizersMailer.approved_text(users(:player_one)) }
          assert_select "select[name=language] option[selected][value=#{language}]", 1, "country #{country.inspect}"
          assert_select "button[type=submit]", text: "Approve and send e-mail"
        end
      end
      assert_select "form[data-welcome]", 1
    end

    test "approving sends the text as it was left in the window, in the language chosen there" do
      assert_emails(1) do
        patch approve_admin_organizer_path(@with_account), params: { text: " Olá!\r\n\r\nBem-vindo. ", language: "pt" }
      end

      mail = ActionMailer::Base.deliveries.last
      assert_equal "Já podes organizar no Grindin Station", mail.subject
      assert_match(/\AOlá!\n\nBem-vindo\.\n\nhttp/, mail.text_part.decoded.delete("\r"))
    end

    test "a request another admin answered in the same instant is not approved nor declined again" do
      stale = WaitlistSignup.find(@with_account.id)
      WaitlistSignup.find(@with_account.id).update!(approved_at: 1.minute.ago)
      WaitlistSignup.define_singleton_method(:find) { |*| stale }

      assert_no_emails { patch approve_admin_organizer_path(@with_account) }
      assert_equal I18n.t("admin.organizers.not_pending"), flash[:alert]
      patch decline_admin_organizer_path(@with_account)
      assert_equal I18n.t("admin.organizers.not_pending"), flash[:alert]
      assert_nil users(:player_one).reload.event_organizer
    ensure
      WaitlistSignup.singleton_class.remove_method(:find)
    end

    test "an empty text or an unknown language falls back to the usual e-mail" do
      assert_emails(1) do
        patch approve_admin_organizer_path(@with_account), params: { text: "  ", language: "xx" }
      end

      mail = ActionMailer::Base.deliveries.last
      assert_equal "You can now organise on Grindin Station", mail.subject
      assert_includes mail.text_part.decoded.delete("\r"), OrganizersMailer.approved_text(users(:player_one))
    end

    test "a text that is not plain text is not a 500, and a very long one is refused with nobody approved" do
      assert_no_emails do
        patch approve_admin_organizer_path(@with_account), params: { text: "a" * 2001, language: "en" }
      end
      assert_equal "The message has 2000 characters at most.", flash[:alert]
      assert_nil @with_account.reload.approved_at

      patch approve_admin_organizer_path(@with_account), params: { text: ["x"], language: { a: "b" } }
      assert_redirected_to admin_organizers_path
    end

    test "approving someone who already organises keeps the one organizer" do
      signup = WaitlistSignup.create!(name: "Org", email: users(:organizer_user).email_address)

      assert_no_difference -> { EventOrganizer.count } do
        patch approve_admin_organizer_path(signup)
      end

      assert_not_nil signup.reload.approved_at
    end

    test "a signup without an account cannot be approved" do
      assert_no_emails do
        assert_no_difference -> { EventOrganizer.count } do
          patch approve_admin_organizer_path(@without_account)
        end
      end

      assert_redirected_to admin_organizers_path
      assert_equal I18n.t("admin.organizers.no_account_alert"), flash[:alert]
      assert_nil @without_account.reload.approved_at
    end

    test "declining stamps declined_at, audits and sends nothing" do
      assert_no_emails do
        patch decline_admin_organizer_path(@without_account)
      end

      assert_redirected_to admin_organizers_path
      assert_not_nil @without_account.reload.declined_at
      assert_equal ["organizer_declined", @without_account],
                   [AuditEvent.recent.first.action, AuditEvent.recent.first.subject]
      get admin_organizers_path(filter: "declined")

      assert_select "tr[data-signup='#{@without_account.id}']"
    end

    test "an approved signup cannot be declined" do
      @with_account.update!(approved_at: Time.current)

      patch decline_admin_organizer_path(@with_account)

      assert_nil @with_account.reload.declined_at
    end

    test "the organizers list shows name, e-mail and events count" do
      organizer = event_organizers(:standard_organizer)

      get admin_organizers_path

      assert_select "[data-organizer='#{organizer.id}']",
                    text: /#{Regexp.escape(organizer.user.email_address)}.*#{organizer.events.count}/m
    end

    test "suspend takes organizer access away and hides unfinished events, keeping finished ones" do
      organizer = event_organizers(:standard_organizer)
      owner = organizer.user
      open_event = TournamentBuilder.build(players: 4, organizer: organizer, state: :registration_open)
      done = TournamentBuilder.build(players: 4, organizer: organizer)
      done.update_columns(state: Tournament.states[:finished]) # rubocop:disable Rails/SkipsModelValidations

      assert_difference -> { AuditEvent.where(action: "organizer_suspended").count }, 1 do
        patch admin_suspend_organizer_path(organizer)
      end
      assert_predicate organizer.reload, :suspended?
      assert_not owner.reload.organizer?
      assert_nil owner.staff_role_for(open_event)
      assert_not_includes Tournament.visible, open_event
      assert_includes Tournament.visible, done
      get admin_organizers_path
      assert_select "[data-organizer='#{organizer.id}']", 0
      get admin_organizers_path(show: "removed")
      assert_select "[data-organizer='#{organizer.id}'] button", text: "Give access back"

      delete session_path
      get play_event_path(open_event.slug)
      assert_response :not_found
      get play_event_path(done.slug)
      assert_response :success
      sign_in owner
      get organizer_tournament_path(open_event)
      assert_response :redirect
    end

    test "restore gives a suspended organizer the access and the public events back" do
      organizer = event_organizers(:standard_organizer)
      owner = organizer.user
      open_event = TournamentBuilder.build(players: 4, organizer: organizer, state: :registration_open)
      organizer.update!(suspended_at: 1.day.ago)

      assert_difference -> { AuditEvent.where(action: "organizer_restored").count }, 1 do
        patch admin_restore_organizer_path(organizer)
      end
      assert_not organizer.reload.suspended?
      assert_predicate owner.reload, :organizer?
      assert_includes Tournament.visible, open_event
    end

    test "each list has its own search, by name or e-mail" do
      row = "[data-organizer='#{event_organizers(:standard_organizer).id}']"

      get admin_organizers_path(q: "nobody")
      assert_select "tr[data-signup='#{@without_account.id}']"
      assert_select "tr[data-signup='#{@with_account.id}']", count: 0
      assert_select "input[name=q][value=nobody]"
      assert_select row

      get admin_organizers_path(name: "nobody")
      assert_select row, 0
      assert_select "tr[data-signup]", 2

      get admin_organizers_path(name: "Tournament Org")
      assert_select row
      assert_select "input[name=name][value='Tournament Org']"
    end

    test "an organizer opens to what they wrote when they asked" do
      user = users(:player_two)
      organizer = EventOrganizer.create!(user: user)
      WaitlistSignup.create!(name: user.name, email: user.email_address, approved_at: 1.day.ago, kind: "store",
                             events_per_month: "3_5", players_per_event: "16_32",
                             created_at: Time.zone.local(2026, 11, 12),
                             description: "We opened the store in March\nand play cEDH on Fridays.")

      get admin_organizers_path

      assert_select "[data-organizer='#{organizer.id}'] [data-request]" do
        assert_select "*", text: /12 Nov 2026/
        assert_select "*", text: /Store.*3–5.*16–32/
        assert_select "[data-request-text]", text: /We opened the store in March\s+and play cEDH on Fridays\./
      end
    end

    test "the request is still found after the person changed e-mail; without one the page says so" do
      user = users(:player_one)
      @with_account.update!(description: "We run the Porto cEDH group and want events.")
      patch approve_admin_organizer_path(@with_account)
      user.update!(email_address: "another@example.com")

      get admin_organizers_path

      assert_select "[data-organizer='#{user.reload.event_organizer.id}'] [data-request-text]", text: /Porto cEDH group/
      assert_select "[data-organizer='#{event_organizers(:standard_organizer).id}'] [data-no-request]"
    end

    test "who uses it: events, the last one and the last sign-in; No events lists only who made none" do
      organizer = event_organizers(:standard_organizer)
      organizer.events.update_all(start_time: 1.year.ago, date_tba: false) # rubocop:disable Rails/SkipsModelValidations
      event = TournamentBuilder.build(players: 4, organizer: organizer, state: :registration_open)
      event.update_columns(start_time: Time.zone.local(2026, 12, 19, 15)) # rubocop:disable Rails/SkipsModelValidations
      AuditEvent.create!(action: "sign_in", actor_user: organizer.user, created_at: Time.zone.local(2026, 12, 20, 10))
      AuditEvent.create!(action: "sign_in", actor_user: organizer.user, created_at: Time.zone.local(2026, 11, 2, 10))
      idle = EventOrganizer.create!(user: users(:player_two))

      get admin_organizers_path
      assert_select "[data-organizer='#{organizer.id}'] summary" do
        assert_select "[data-events]", text: organizer.events.count.to_s
        assert_select "[data-last-event]", text: "19 Dec 2026"
        assert_select "[data-last-sign-in]", text: "20 Dec 2026"
      end
      assert_select "[data-organizer='#{idle.id}'] [data-last-event]", text: "Never"
      assert_select "a[data-show=no_events]", text: /No events \d+/

      get admin_organizers_path(show: "no_events")
      assert_select "[data-organizer='#{idle.id}']"
      assert_select "[data-organizer='#{organizer.id}']", 0
    end

    test "whoever lost the access and asks again has it back once approved" do
      organizer = EventOrganizer.create!(user: users(:player_one), suspended_at: 1.day.ago)

      assert_difference -> { AuditEvent.where(action: "organizer_restored").count }, 1 do
        patch approve_admin_organizer_path(@with_account)
      end

      assert_not organizer.reload.suspended?
      assert_predicate users(:player_one).reload, :organizer?
    end

    test "a deleted account shows nothing of what the person wrote" do
      user = users(:player_one)
      @with_account.update!(description: "We run the Porto cEDH group and want events.")
      patch approve_admin_organizer_path(@with_account)
      Accounts::Anonymize.call(user: user)

      get admin_organizers_path
      assert_select "[data-organizer='#{user.reload.event_organizer.id}'] [data-no-request]"
      assert_select "[data-admin-organizers]", text: /Porto cEDH group/, count: 0
      get admin_organizers_path(show: "no_events")
      assert_select "[data-organizer='#{user.event_organizer.id}']", 0
    end

    test "the last event has the day of its own time zone" do
      organizer = event_organizers(:standard_organizer)
      event = TournamentBuilder.build(players: 4, organizer: organizer, state: :registration_open)
      # rubocop:disable Rails/SkipsModelValidations
      organizer.events.update_all(start_time: 1.year.ago)
      event.update_columns(time_zone: "America/Chicago", start_time: Time.utc(2026, 12, 16, 1))
      # rubocop:enable Rails/SkipsModelValidations

      get admin_organizers_path
      assert_select "[data-organizer='#{organizer.id}'] [data-last-event]", text: "15 Dec 2026"
    end

    test "a page past the last one shows the last one" do
      get admin_organizers_path(organizers_page: 9)
      assert_select "[data-organizer='#{event_organizers(:standard_organizer).id}']"
    end

    test "the access of an organizer without events is taken away too, nothing deleted, and given back" do
      organizer = EventOrganizer.create!(user: users(:player_two))

      assert_no_difference -> { EventOrganizer.count } do
        patch admin_suspend_organizer_path(organizer, show: "no_events")
      end
      assert_redirected_to admin_organizers_path(show: "no_events")
      follow_redirect!
      assert_select "[data-organizer='#{organizer.id}']", 0

      get admin_organizers_path(show: "removed")
      assert_select "[data-organizer='#{organizer.id}'] form[action^='#{admin_restore_organizer_path(organizer)}']"
      patch admin_restore_organizer_path(organizer)
      assert_not organizer.reload.suspended?
    end

    test "an unknown filter falls back to pending; array params are ignored" do
      get admin_organizers_path(filter: "bogus", q: ["x"], show: "bogus", name: ["x"], organizers_page: ["1"])

      assert_response :success
      assert_select "tr[data-signup='#{@with_account.id}']"
    end

    test "the index loads the signups' accounts without N+1" do
      WaitlistSignup.create!(name: "Two", email: users(:player_two).email_address)
      EventOrganizer.create!(user: users(:player_three))

      Prosopite.scan
      get admin_organizers_path
      Prosopite.finish

      assert_response :success
    end

    test "non-admins get 404" do
      sign_in users(:player_one)

      get admin_organizers_path
      assert_response :not_found

      patch approve_admin_organizer_path(@with_account)
      assert_response :not_found
      assert_nil @with_account.reload.approved_at
    end

    private

    def sign_in(user)
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end
  end
end
