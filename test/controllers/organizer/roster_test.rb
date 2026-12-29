# frozen_string_literal: true

require "test_helper"

module Organizer
  # The day roster: check-in, payment, drops, no-shows, waitlist and late registration.
  class RosterTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
    setup do
      @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                            state: :registration_closed)
      @participant = @tournament.event_participants.first
      @users =
        %w[organizer judge scorekeeper].index_with do |role|
          user = User.create!(name: role, email_address: "#{role}-#{SecureRandom.hex(3)}@example.com",
                              password: "password123")
          EventStaff.create!(event: @tournament, user: user, role: role)
          user
        end
    end

    test "check in everyone checks in the enrolled players who were not, and the button leaves" do
      sign_in_as("scorekeeper")
      @participant.update!(checked_in: true)
      stamped = @participant.reload.checked_in_at
      get organizer_tournament_event_participants_path(@tournament, layout: "application")
      assert_select "form[action$='/event_participants/check_in_all']", 1

      patch check_in_all_organizer_tournament_event_participants_path(@tournament)

      assert_redirected_to organizer_tournament_event_participants_path(@tournament, layout: "application")
      assert_equal "3 players checked in.", flash[:notice]
      assert(@tournament.event_participants.reload.all? { |p| p.checked_in? && p.checked_in_at })
      assert_equal stamped, @participant.reload.checked_in_at
      follow_redirect!
      assert_select "form[action$='/event_participants/check_in_all']", 0
    end

    test "the Several tab adds one guest per pasted line, or none when a line is refused" do
      sign_in_as("organizer")
      add =
        lambda do |names, terms: "1"|
          post organizer_tournament_event_participants_path(@tournament),
               params: { mode: "list", names: names, event_participant: { accepted_terms: terms } }
        end

      assert_difference -> { @tournament.event_participants.count }, 3 do
        add.call("Ana Silva\n  Rui   Costa \n\nAna Silva\nMarta Reis\n")
      end
      assert_equal "3 players added.", flash[:notice]
      names = @tournament.event_participants.reload.map(&:name)
      assert_empty ["Ana Silva", "Marta Reis", "Rui Costa"] - names

      assert_no_difference -> { @tournament.event_participants.count } do
        add.call("Novo Jogador\nAna Silva")
        assert_response :unprocessable_entity
        assert_select "[data-errors]", text: /Ana Silva/
        assert_select "textarea[name=names]", text: /Novo Jogador/
        add.call("   \n")
        assert_select "[data-errors]", text: /at least one name/
        add.call("Sem Regras", terms: "0")
        assert_response :unprocessable_entity
      end
    end

    test "a line of Several with an @handle adds that account, the others stay guests; an unknown handle adds nobody" do
      sign_in_as("organizer")
      account = User.create!(name: "Pedro Alves", email_address: "pa@example.org", password: "password123")
      hidden = User.create!(name: "Ana Oculta", email_address: "ao@example.org", password: "password123",
                            visibility: "private")
      add =
        lambda do |names|
          post organizer_tournament_event_participants_path(@tournament),
               params: { mode: "list", names: names, event_participant: { accepted_terms: "1" } }
        end

      ["Rui Costa\nAna @nobody-here", "Ana Oculta @#{hidden.handle}"].each do |names|
        assert_no_difference(-> { EventParticipant.count }) { add.call(names) }
        assert_select "[data-errors]", text: /@(nobody-here|#{hidden.handle})/
      end

      assert_difference(-> { @tournament.event_participants.count }, 2) do
        add.call("Rui Costa\nPedro Alves @#{account.handle.upcase}\n@#{account.handle}\n")
      end
      entry = @tournament.event_participants.find_by!(player: account.player)
      assert entry.added_by_organizer?, "the organizer does not know their e-mail"
      assert_equal 1, @tournament.event_participants.joins(:player).where(players: { guest_name: "Rui Costa" }).count
    end

    test "on Manually a name picked from the list is that account, a name only typed is a guest" do
      sign_in_as("organizer")
      account = User.create!(name: "Pedro Alves", email_address: "pa@example.org", password: "password123")
      add =
        lambda do |**entry|
          post organizer_tournament_event_participants_path(@tournament),
               params: { mode: "manual", event_participant: { accepted_terms: "1" }.merge(entry) }
        end

      add.call(player_name: "Pedro Alves", player_id: "")
      assert_equal "Pedro Alves", @tournament.event_participants.order(:created_at).last.player.guest_name
      add.call(player_name: "ped", player_id: account.player.id)
      entry = @tournament.event_participants.find_by!(player: account.player)
      assert_equal ["Pedro Alves", true], [entry.name, entry.added_by_organizer?]
    end

    test "a scorekeeper checks a player in and out and marks them paid" do
      sign_in_as("scorekeeper")

      patch check_in_organizer_tournament_event_participant_path(@tournament, @participant)
      assert_redirected_to organizer_tournament_event_participants_path(@tournament, layout: "application")
      @participant.reload
      assert @participant.checked_in?
      assert_not_nil @participant.checked_in_at

      patch mark_paid_organizer_tournament_event_participant_path(@tournament, @participant)
      assert @participant.reload.paid?

      patch undo_check_in_organizer_tournament_event_participant_path(@tournament, @participant)
      @participant.reload
      assert_not @participant.checked_in?
      assert_nil @participant.checked_in_at

      patch mark_unpaid_organizer_tournament_event_participant_path(@tournament, @participant)
      assert_not @participant.reload.paid?
    end

    test "scorekeepers cannot drop or promote; judges can" do
      sign_in_as("scorekeeper")
      patch drop_organizer_tournament_event_participant_path(@tournament, @participant), params: { reason: "no_show" }
      assert_refused
      patch promote_organizer_tournament_event_participant_path(@tournament, @participant)
      assert_refused
      assert_not @participant.reload.dropped?

      sign_in_as("judge")
      patch drop_organizer_tournament_event_participant_path(@tournament, @participant), params: { reason: "no_show" }
      assert @participant.reload.dropped?
    end

    test "an organizer records a no-show and promotes from the waitlist before the swiss" do
      waiting = @tournament.event_participants.second
      waiting.update!(waitlisted: true, waitlist_position: 1)
      sign_in_as("organizer")

      patch drop_organizer_tournament_event_participant_path(@tournament, @participant), params: { reason: "no_show" }
      assert_equal "no_show", @participant.reload.drop_reason
      assert @participant.dropped?
      assert_not waiting.reload.waitlisted?, "the drop promotes the first on the waitlist"

      waiting.update!(waitlisted: true, waitlist_position: 1)
      patch promote_organizer_tournament_event_participant_path(@tournament, waiting)
      assert_not waiting.reload.waitlisted?
      assert_nil waiting.waitlist_position
    end

    test "an organizer invites a waiting player: a notification and an e-mail, the row says Invite sent" do
      waiting = @tournament.event_participants.second
      waiting.update!(waitlisted: true, waitlist_position: 1)
      sign_in_as("organizer")

      assert_enqueued_emails 1 do
        patch invite_organizer_tournament_event_participant_path(@tournament, waiting)
      end
      assert waiting.reload.place_offered?
      assert_equal ["waitlist_invited"], waiting.player.user.notifications.map(&:kind)

      get organizer_tournament_event_participants_path(@tournament, layout: "application")
      assert_select "[data-waitlist-row='#{waiting.id}'] [data-waitlist-invite-state=sent]", text: "Invite sent"

      waiting.decline_place!
      get organizer_tournament_event_participants_path(@tournament, layout: "application")
      assert_select "[data-waitlist-row='#{waiting.id}'] [data-waitlist-invite-state=declined]", text: "Declined"
      assert_select "[data-waitlist-row='#{waiting.id}'] [data-waitlist-invite]", text: /Invite again/
    end

    test "an invite is refused once the swiss started" do
      waiting = @tournament.event_participants.second
      waiting.update!(waitlisted: true, waitlist_position: 1)
      @tournament.update_column(:state, "swiss") # rubocop:disable Rails/SkipsModelValidations
      sign_in_as("organizer")

      patch invite_organizer_tournament_event_participant_path(@tournament, waiting)
      assert_nil waiting.reload.waitlist_invite
    end

    test "promotion is refused once the swiss started" do
      waiting = @tournament.event_participants.second
      waiting.update!(waitlisted: true, waitlist_position: 1)
      @tournament.update_column(:state, "swiss") # rubocop:disable Rails/SkipsModelValidations
      sign_in_as("organizer")

      patch promote_organizer_tournament_event_participant_path(@tournament, waiting)
      assert waiting.reload.waitlisted?
      assert_equal I18n.t("flash.alert.registration_closed"), flash[:alert]
    end

    # Several waiting players move into the bracket at once, first in line first.
    test "an organizer adds the first N of the waiting list at once" do
      waiting = @tournament.event_participants.order(:id).last(3)
      waiting.each.with_index(1) { |entry, position| entry.update!(waitlisted: true, waitlist_position: position) }
      sign_in_as("organizer")

      get organizer_tournament_event_participants_path(@tournament, layout: "application")
      assert_select "[data-waitlist] form[action$='/event_participants/promote_next'] input[name=count][max='3']", 1

      patch promote_next_organizer_tournament_event_participants_path(@tournament), params: { count: 2 }

      assert_redirected_to organizer_tournament_event_participants_path(@tournament, layout: "application")
      assert_equal "2 players added to the bracket.", flash[:notice]
      assert_equal([false, false, true], waiting.map { |entry| entry.reload.waitlisted? })
      assert_equal 1, waiting.last.waitlist_position, "the one left moves to the front of the line"
      notified = waiting.map { |entry| entry.player.user.notifications.where(kind: "waitlist_promoted").count }
      assert_equal [1, 1, 0], notified, "each player added hears it once; the one still waiting does not"
    end

    test "adding the first N asks for more than are waiting: everyone waiting is added" do
      waiting = @tournament.event_participants.order(:id).last(2)
      waiting.each.with_index(1) { |entry, position| entry.update!(waitlisted: true, waitlist_position: position) }
      sign_in_as("judge")

      patch promote_next_organizer_tournament_event_participants_path(@tournament), params: { count: 9 }

      assert_equal "2 players added to the bracket.", flash[:notice]
      assert(waiting.none? { |entry| entry.reload.waitlisted? })
    end

    # The player limit never stops the organizer; they may add more than it allows.
    test "adding the first N may go past the player limit" do
      waiting = @tournament.event_participants.order(:id).last(2)
      waiting.each.with_index(1) { |entry, position| entry.update!(waitlisted: true, waitlist_position: position) }
      limit = @tournament.event_participants.enrolled.count
      @tournament.update!(maximum_participants: limit)
      sign_in_as("organizer")

      patch promote_next_organizer_tournament_event_participants_path(@tournament), params: { count: 2 }

      assert_equal "2 players added to the bracket.", flash[:notice]
      assert(waiting.none? { |entry| entry.reload.waitlisted? })
      assert_equal limit + 2, @tournament.event_participants.enrolled.count
    end

    test "adding the first N skips a waiting player who dropped: the next in line goes in" do
      waiting = @tournament.event_participants.order(:id).last(3)
      waiting.each.with_index(1) { |entry, position| entry.update!(waitlisted: true, waitlist_position: position) }
      waiting.second.update!(dropped: true, drop_reason: "drop")
      sign_in_as("organizer")

      patch promote_next_organizer_tournament_event_participants_path(@tournament), params: { count: 2 }

      assert_equal "2 players added to the bracket.", flash[:notice]
      assert_not waiting.first.reload.waitlisted?
      assert_not waiting.last.reload.waitlisted?
      assert waiting.second.reload.dropped?, "a dropped player never comes back through the waiting list"
    end

    test "adding the first N is refused to scorekeepers and once the swiss started" do
      waiting = @tournament.event_participants.order(:id).last(2)
      waiting.each.with_index(1) { |entry, position| entry.update!(waitlisted: true, waitlist_position: position) }
      sign_in_as("scorekeeper")
      patch promote_next_organizer_tournament_event_participants_path(@tournament), params: { count: 2 }
      assert_refused

      @tournament.update_column(:state, "swiss") # rubocop:disable Rails/SkipsModelValidations
      sign_in_as("organizer")
      patch promote_next_organizer_tournament_event_participants_path(@tournament), params: { count: 2 }
      assert_equal I18n.t("flash.alert.registration_closed"), flash[:alert]
      assert(waiting.all? { |entry| entry.reload.waitlisted? })
    end

    test "counters and the status filter" do
      participants = @tournament.event_participants.order(:id).to_a
      participants[0].update!(checked_in: true)
      participants[1].update!(dropped: true, drop_reason: "drop")
      participants[2].update!(waitlisted: true, waitlist_position: 1)
      sign_in_as("scorekeeper")

      get organizer_tournament_event_participants_path(@tournament, layout: "application")
      assert_response :success
      assert_select "#roster_count_enrolled", "2"
      assert_select "#roster_count_checked_in", "1"
      assert_select "#roster_count_waitlisted", "1"
      assert_select "#roster_count_dropped", "1"

      get organizer_tournament_event_participants_path(@tournament, layout: "application", status: "waitlisted")
      assert_select "tbody tr[id^=event_participant_]", 0
      assert_select "[data-waitlist] [data-waitlist-row='#{participants[2].id}']"
      assert_select "[data-waitlist] form", 0, "a scorekeeper neither promotes nor removes"

      get organizer_tournament_event_participants_path(@tournament, layout: "application", status: "checked_in")
      assert_select "tbody tr[id^=event_participant_]", 1
      assert_select "tbody tr##{ActionView::RecordIdentifier.dom_id(participants[0])}"
    end

    test "the organizer cannot add players once the swiss started" do
      @tournament.update_column(:state, "swiss") # rubocop:disable Rails/SkipsModelValidations
      sign_in_as("organizer")

      assert_no_difference -> { EventParticipant.count } do
        post organizer_tournament_event_participants_path(@tournament),
             params: { event_participant: { player_name: "Late", player_email: "late@example.com",
                                            accepted_terms: "1" } }
      end
      assert_equal I18n.t("flash.alert.registration_closed"), flash[:alert]
    end

    test "public registration is closed once the swiss started" do
      @tournament.update_column(:state, "swiss") # rubocop:disable Rails/SkipsModelValidations
      sign_in_user(users(:player_one))

      # The old sign-up page no longer opens (2026-12-13): it goes to the event page, and signing up stays refused.
      get new_tournament_event_participant_path(@tournament)
      assert_redirected_to play_event_path(@tournament.slug)

      assert_no_difference -> { EventParticipant.count } do
        post tournament_event_participants_path(@tournament),
             params: { event_participant: { accepted_terms: "1" } }
      end
      assert_equal I18n.t("flash.alert.registration_closed"), flash[:alert]
    end

    test "public registration goes to the waitlist when full, or is refused without one" do
      @tournament.update_column(:state, Tournament.states[:registration_open]) # rubocop:disable Rails/SkipsModelValidations
      @tournament.update!(maximum_participants: 4)
      sign_in_user(users(:player_one))

      post tournament_event_participants_path(@tournament), params: { event_participant: { accepted_terms: "1" } }
      assert_equal I18n.t("flash.alert.registration_full"), flash[:alert]

      @tournament.update!(waitlist_enabled: true)
      post tournament_event_participants_path(@tournament), params: { event_participant: { accepted_terms: "1" } }
      assert_redirected_to tournament_path(@tournament)
      assert_nil flash[:notice], "the waiting list is announced in the notifications, not over the event"
      entry = @tournament.event_participants.find_by(player: players(:player_one))
      assert entry.waitlisted?
      notice = users(:player_one).notifications.sole
      assert_equal ["waitlisted", entry], [notice.kind, notice.subject]

      get notifications_path
      assert_select "[data-notification] a[href=?]", play_event_path(@tournament.slug),
                    text: "You are on the waiting list for #{@tournament.name}: place 1."

      entry.promote!
      assert_equal ["waitlist_promoted"], users(:player_one).notifications.reload.map(&:kind)
      get notifications_path
      assert_select "[data-notification] a", text: "A place opened at #{@tournament.name}: you are registered."
    end

    test "public registration still requires the terms" do
      @tournament.update_column(:state, "registration_open") # rubocop:disable Rails/SkipsModelValidations
      sign_in_user(users(:player_one))

      assert_no_difference -> { EventParticipant.count } do
        post tournament_event_participants_path(@tournament), params: { event_participant: { accepted_terms: "0" } }
      end
      assert_redirected_to @tournament
      assert flash[:alert].present?
    end

    test "an enrolled player cancelling before the swiss lets the first on the waitlist in" do
      first, second = waitlist_players
      leaving = @tournament.event_participants.enrolled.first
      leaving.player.user.update!(password: "password123")
      sign_in_user(leaving.player.user)

      assert_difference -> { EventParticipant.count }, -1 do
        delete tournament_event_participant_path(@tournament, leaving)
      end
      assert_redirected_to tournament_path(@tournament)
      assert_not first.reload.waitlisted?
      assert_equal 1, second.reload.waitlist_position
    end

    test "a waitlisted player cancelling promotes no one and closes the gap" do
      first, second = waitlist_players
      sign_in_user(users(:player_one))

      delete tournament_event_participant_path(@tournament, first)

      assert_not EventParticipant.exists?(first.id)
      assert second.reload.waitlisted?
      assert_equal 1, second.waitlist_position
      assert_equal 4, @tournament.reload.playing_participants_count
    end

    test "cancelling after the swiss started is a drop" do
      @tournament.update_column(:state, "swiss") # rubocop:disable Rails/SkipsModelValidations
      leaving = @tournament.event_participants.first
      leaving.player.user.update!(password: "password123")
      sign_in_user(leaving.player.user)

      assert_no_difference -> { EventParticipant.count } do
        delete tournament_event_participant_path(@tournament, leaving)
      end
      leaving.reload
      assert leaving.dropped?
      assert_equal "drop", leaving.drop_reason
    end

    private

    # Fills the 4-player event and puts players one and two on its waitlist.
    def waitlist_players
      @tournament.update_column(:state, "registration_open") # rubocop:disable Rails/SkipsModelValidations
      @tournament.reload.update!(maximum_participants: 4, waitlist_enabled: true)
      %i[player_one player_two].map { |name| Registrations::Enroll.call(event: @tournament, player: players(name)) }
    end

    def assert_refused
      assert_redirected_to organizer_root_path
      assert_equal I18n.t("flash.alert.not_allowed"), flash[:alert]
    end

    def sign_in_as(role)
      sign_in_user(@users.fetch(role))
    end

    def sign_in_user(user)
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end
  end
end
