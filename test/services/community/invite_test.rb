# frozen_string_literal: true

require "test_helper"

module Community
  # An organizer invites people who played their tournaments to one of their events.
  class InviteTest < ActiveSupport::TestCase # rubocop:disable Metrics/ClassLength
    include ActionMailer::TestHelper
    include CommunityWorld
    include Collaborators

    setup do
      @organizer = other_organizer
      @me = @organizer.user
      @rita, @marek, @ines = %w[Rita Marek Ines].map { |name| community_player(name) }
      played([@rita, @marek, @ines])
      @event = open_event(invitation_only: true)
    end

    def invite(*players, event: @event, by: @me, organizer: @organizer)
      Invite.call(organizer: organizer, by: by, event: event, player_ids: players.map { |p| p.try(:id) || p })
    end

    def refusal
      yield
      flunk "not refused"
    rescue Refused => e
      e.reason
    end

    def invited(event = @event) = event.event_invitations.map { |row| row.user.name }.sort

    test "each gets one invitation and one e-mail, the event's own mail, audited with the count" do
      assert_emails(2) { perform_enqueued_jobs { assert_equal 2, invite(@rita, @marek) } }

      assert_equal %w[Marek Rita], invited
      assert_equal [@me.id], @event.event_invitations.distinct.pluck(:invited_by_id)
      assert_equal I18n.t("invitations_mailer.invited.subject", event: @event.name),
                   ActionMailer::Base.deliveries.last.subject
      audit = AuditEvent.for_action("community_invited").sole
      assert_equal [@me, @organizer, @event, { "count" => 2 }],
                   [audit.actor_user, audit.subject, audit.event, audit.data]
      assert @event.invited?(@rita.user)
    end

    test "to an event organized with somebody else, the mail names who invited, not who created it" do
      theirs = open_event("Theirs", organizer: event_organizers(:standard_organizer))
      EventStaff.create!(event: theirs, user: @me, role: "organizer")
      perform_enqueued_jobs { invite(@rita, event: theirs) }

      ActionMailer::Base.deliveries.last.then { |mail| [mail.text_part, mail.html_part] }.each do |part|
        assert_includes CGI.unescapeHTML(part.decoded), "#{@organizer.name} invited you to Theirs on Grindin Station."
      end
    end

    test "never to an event of a suspended organizer, whose page is closed to everybody" do
      theirs = open_event("Theirs", organizer: event_organizers(:standard_organizer))
      EventStaff.create!(event: theirs, user: @me, role: "organizer")
      assert_includes Invite.events(@me), theirs
      theirs.event_organizer.update!(suspended_at: Time.current)

      assert_not_includes Invite.events(@me), theirs
      assert_equal(:event_closed, refusal { invite(@rita, event: theirs) })
    end

    test "a judge of the event, who cannot play in it, is left out" do
      EventStaff.create!(event: @event, user: @rita.user, role: "judge")
      EventStaff.create!(event: @event, user: @marek.user, role: "scorekeeper")

      assert_equal :judging, Answers.new([@event], [@rita.user_id]).of(@event.id, @rita.user_id)
      assert_equal 1, invite(@rita, @marek)
      assert_equal %w[Marek], invited
    end

    test "asked again nobody gets anything, and nothing is audited" do
      invite(@rita)

      assert_no_enqueued_emails { assert_equal 0, invite(@rita, @rita) }
      assert_equal 1, AuditEvent.for_action("community_invited").count
    end

    test "the preview says who gets one and why the others do not" do
      gone, blocked, silent = %w[Gone Blocked Silent].map { |name| community_player(name) }
      played([gone, blocked, silent, dropped = community_player("Dropped"), waiting = community_player("Waiting")])
      entry(@event, @marek)
      entry(@event, dropped, dropped: true)
      entry(@event, waiting, waitlisted: true)
      @event.event_invitations.create!(user: @ines.user, declined_at: Time.current)
      @event.event_invitations.create!(user: @rita.user)
      blocked.user.update!(blocked_at: Time.current)
      silent.user.update!(organizer_messages: false)
      free = community_player("Free").tap { |player| played([player]) }
      Accounts::Anonymize.call(user: gone.user)

      everybody = [@rita, @marek, @ines, gone, blocked, silent, dropped, waiting, free]
      list = Invite.preview(organizer: @organizer, by: @me, event: @event, player_ids: everybody.map(&:id))
      assert_equal({ to_invite: %w[Free], registered: %w[Dropped Marek Waiting], judging: [], invited: %w[Rita],
                     declined: %w[Ines], not_taking: %w[Blocked Silent] },
                   list.to_h.transform_values { |users| users.map(&:name).sort })
      assert_equal 1, invite(*everybody)
      assert_equal %w[Free Ines Rita], invited
    end

    test "who said no is not asked again" do
      @event.event_invitations.create!(user: @rita.user, declined_at: 1.day.ago)

      assert_no_enqueued_emails { assert_equal 0, invite(@rita) }
      assert_predicate @event.event_invitations.sole, :declined?
    end

    test "only this organizer's players, whatever is sent" do
      stranger = community_player("Stranger")
      played([stranger], organizer: event_organizers(:standard_organizer))
      played([unfinished = community_player("Unfinished")], state: "swiss")

      assert_equal 1, invite(@rita, stranger, unfinished, SecureRandom.uuid, "' OR 1=1", nil)
      assert_equal %w[Rita], invited
    end

    test "only an event they own or organize as staff" do
      host = event_organizers(:standard_organizer)
      theirs = open_event("Theirs", organizer: host)
      assert_equal(:not_yours, refusal { invite(@rita, event: theirs) })
      peek = refusal { Invite.preview(organizer: @organizer, by: @me, event: theirs, player_ids: [@rita.id]) }
      assert_equal :not_yours, peek

      staff = EventStaff.create!(event: theirs, user: @me, role: "judge")
      assert_equal(:not_yours, refusal { invite(@rita, event: theirs) })
      staff.update!(role: "scorekeeper")
      assert_equal(:not_yours, refusal { invite(@rita, event: theirs) })
      staff.update!(role: "organizer")
      assert_equal 1, invite(@rita, event: theirs)
    end

    test "only the organizer's own person, while the account is active" do
      assert_equal(:not_yours, refusal { invite(@rita, by: users(:organizer_user)) })
      @organizer.update!(suspended_at: Time.current)
      assert_equal(:not_yours, refusal { invite(@rita) })
      assert_empty invited
    end

    test "only while the event takes registrations and is not over" do
      stale = Tournament.find(@event.id)
      @event.update!(state: :registration_closed)
      assert_equal(:event_closed, refusal { invite(@rita, event: stale) })
      over = open_event("Over", start_time: 2.days.ago, end_time: 1.day.ago)
      assert_equal(:event_closed, refusal { invite(@rita, event: over) })
      draft = open_event("Draft").tap { |event| event.update_columns(state: "draft") } # rubocop:disable Rails/SkipsModelValidations
      assert_equal(:event_closed, refusal { invite(@rita, event: draft) })
    end

    test "the events offered: theirs as organizer, open and to come, soonest first" do
      later = open_event("Later", start_time: 60.days.from_now, end_time: 61.days.from_now)
      open_event("Over", start_time: 2.days.ago, end_time: 1.day.ago)
      announced = open_event("To be announced", start_time: 2.days.ago, end_time: 1.day.ago, date_tba: true)
      open_event("Closed", state: :registration_closed)
      staffed = open_event("Staffed", organizer: event_organizers(:standard_organizer),
                                      start_time: 1.day.from_now, end_time: 2.days.from_now)
      EventStaff.create!(event: staffed, user: @me, role: "organizer")
      judged = open_event("Judged", organizer: event_organizers(:standard_organizer))
      EventStaff.create!(event: judged, user: @me, role: "judge")

      assert_equal [announced, staffed, @event, later], Invite.events(@me).to_a
    end

    test "where each player stands in each event, for the marks beside them" do
      other = open_event("Porto Masters")
      entry(@event, @rita)
      @event.event_invitations.create!(user: @rita.user)
      other.event_invitations.create!(user: @rita.user, declined_at: Time.current)
      other.event_invitations.create!(user: @marek.user)
      users = [@rita, @marek].map(&:user_id)

      answers = Answers.new([@event, other], users)
      assert_equal([:registered, :declined, nil, :invited],
                   users.product([@event, other]).map { |user, event| answers.of(event.id, user) })
    end

    test "at most five hundred at once and in 24 hours, an invitation taken back counting too" do
      assert_equal(:too_many, refusal { invite(*Array.new(501) { SecureRandom.uuid }) })
      Audit.record("community_invited", actor: @me, subject: @organizer, count: 498)
      Audit.record("community_invited", actor: @me, subject: event_organizers(:standard_organizer), count: 400)

      full = assert_raises(Refused) { invite(@rita, @marek, @ines) }
      assert_equal [:day_limit, 2], [full.reason, full.count]
      assert_empty invited
      assert_equal 2, invite(@rita, @marek)
      @event.event_invitations.destroy_all
      assert_equal(:day_limit, refusal { invite(@rita) })

      travel 25.hours
      assert_equal 1, invite(@rita)
    end

    test "an event open to anyone: the invitation is the mail and the mark, registering works as before" do
      open = open_event("Open")
      assert_equal 1, invite(@rita, event: open)

      assert_not Invitations::Decline.open?(open)
      [@rita, community_player("Anybody")].each do |player|
        assert_predicate Registrations::Enroll.call(event: open.reload, player: player), :persisted?
      end
    end
  end
end
