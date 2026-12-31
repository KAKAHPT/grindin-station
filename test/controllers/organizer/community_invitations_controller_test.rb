# frozen_string_literal: true

require "test_helper"

module Organizer
  # Inviting from Community: the window that asks first, then the sending.
  class CommunityInvitationsControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
    include ActionMailer::TestHelper
    include CommunityWorld
    include Collaborators

    FRAME = { "Turbo-Frame" => "modal" }.freeze

    setup do
      @organizer = other_organizer
      @me = @organizer.user
      @rita, @marek, @ines = %w[Rita Marek Ines].map { |name| community_player(name) }
      played([@rita, @marek, @ines], on: 3.days.ago.to_date.iso8601)
      @event = open_event("Lisboa Invitational")
      post session_path, params: { session: { email_address: @me.email_address, password: "password123" } }
    end

    def ask(*players, event: @event, **params)
      post window_organizer_community_invitations_path,
           params: { players: ids(players), event_id: event.id, **params }, headers: FRAME
    end

    def send_to(*players, event: @event, as: :turbo_stream)
      post organizer_community_invitations_path, params: { players: ids(players), event_id: event.id }, as: as,
                                                 headers: FRAME
    end

    def ids(players) = players.map { |player| player.try(:id) || player }.join(" ")

    test "the window names one player, or says how many, and changes nothing" do
      assert_no_difference -> { EventInvitation.count } do
        ask(@rita)
        assert_response :success
        assert_select "turbo-frame#modal h3", text: "Invite Rita to Lisboa Invitational?"
        ask(@rita, @marek, chosen: "1")
        assert_select "h3", text: "Invite 2 players to Lisboa Invitational?"
      end
      assert_select "form[data-community-send][data-chosen][action=?]", organizer_community_invitations_path do
        assert_select "input[name=players][value=?]", ids([@rita, @marek])
        assert_select "button, input[type=submit]", text: "Send 2 invitations"
      end
      assert_select "button", text: "Go back"
    end

    test "the window says who gets none and why" do
      entry(@event, @rita)
      EventInvitation.create!(event: @event, user: @marek.user)
      ask(@rita, @marek, @ines)
      assert_select "[data-community-left-out]", text: "Rita is already registered."
      assert_select "[data-community-left-out]", text: "Marek was already invited."
      assert_select "[data-community-going]", text: "1 invitation goes out by e-mail."

      @ines.user.update!(organizer_messages: false)
      ask(@rita, @marek, @ines)
      assert_select "[data-community-left-out]", text: "Ines takes no invitations."
      assert_select "form[data-community-send]", 0
      assert_select "button", text: "Go back"
    end

    test "a judge of the event reads so in the window" do
      EventStaff.create!(event: @event, user: @rita.user, role: "judge")
      ask(@rita, @marek)
      assert_select "[data-community-left-out=judging]", text: "Rita is a judge of this event."
      assert_select "[data-community-going]", text: "1 invitation goes out by e-mail."
    end

    test "a hidden profile invited from here shows no e-mail in the event's own list, nor is it mailed again there" do
      @rita.user.update!(visibility: "private")
      @event.update!(invitation_only: true)
      send_to(@rita)
      get organizer_tournament_invitations_path(@event)
      assert_select "[data-invitation]", text: /Rita/
      assert_no_match(/@example\.com/, css_select("[data-invitations]").text)

      again = -> { post organizer_tournament_invitations_path(@event), params: { player_id: @rita.id, q: "Rita" } }
      assert_no_enqueued_emails(&again)
      assert_equal I18n.t("invitations.no_account"), flash[:alert]

      # Whoever types the whole e-mail knows it.
      post organizer_tournament_invitations_path(@event),
           params: { player_id: @rita.id, q: @rita.user.email_address }
      get organizer_tournament_invitations_path(@event)
      assert_select "[data-invitation]", text: /p…@example\.com/
    end

    test "an invitation to an event open to anyone opens no door once that event is a circuit's final" do
      send_to(@rita)
      circuit = Circuit.create!(name: "Season", event_organizer: @organizer)
      patch organizer_circuit_path(circuit),
            params: { circuit: { ending: "final", final_event_id: @event.id, final_spots: 1 } }

      assert_predicate @event.reload, :invitation_only
      assert_not @event.invited?(@rita.user)
      assert_raises(Registrations::NotInvited) { Registrations::Enroll.call(event: @event, player: @rita) }
    end

    test "many names end in how many more" do
      players = Array.new(5) { |i| community_player("P#{i}") }
      played(players, on: 3.days.ago.to_date.iso8601)
      players.each { |player| entry(@event, player) }
      ask(*players, @rita)
      assert_select "[data-community-left-out]", text: "P0, P1, P2, and 2 more are already registered."
    end

    test "sending invites and mails once, closes the window and says how many" do
      send_to(@rita, @marek)
      assert_response :success
      assert_select "turbo-stream[action=update][target=modal]", 1
      assert_equal "2 invitations sent.", flash[:notice]

      assert_emails(2) { perform_enqueued_jobs }

      assert_no_enqueued_emails { send_to(@rita, @marek) }
      assert_equal "Nobody was left to invite.", flash[:notice]
      assert_equal 2, @event.event_invitations.count
    end

    test "without scripts it goes back to the page" do
      send_to(@rita, as: nil)
      assert_redirected_to organizer_community_path
    end

    test "players of nobody's or another's community are not invited" do
      stranger = community_player("Stranger")
      ask(stranger, "not-an-id")
      assert_select "form[data-community-send]", 0
      send_to(stranger, "not-an-id")
      assert_equal 0, @event.event_invitations.count
    end

    test "an event that is not theirs, unknown or closed meanwhile is refused in the window" do
      theirs = open_event("Theirs", organizer: event_organizers(:standard_organizer))
      { theirs => "This event is not yours.", @event.tap { |event| event.update_columns(state: "swiss") } => # rubocop:disable Rails/SkipsModelValidations
        "This event no longer takes registrations." }.each do |event, text|
        ask(@rita, event: event)
        assert_response :unprocessable_content
        assert_select "turbo-frame#modal [role=alert]", text: text
        send_to(@rita, event: event)
        assert_response :unprocessable_content
        assert_select "turbo-frame#modal [role=alert]", text: text
      end
      post window_organizer_community_invitations_path, params: { players: @rita.id, event_id: "x" }, headers: FRAME
      assert_response :unprocessable_content
      assert_equal 0, EventInvitation.where(user: @rita.user).count
    end

    test "too many at once and past the day's limit say so" do
      ask(*Array.new(501) { SecureRandom.uuid })
      assert_select "[role=alert]", text: "At most 500 players at once."

      Audit.record("community_invited", actor: @me, subject: @organizer, event: @event, count: 499)
      send_to(@rita, @marek)
      assert_response :unprocessable_content
      assert_select "[role=alert]", text: "Only 1 invitation left today. Choose fewer players."
    end

    test "a judge cannot open or send" do
      judge = community_player("Judge").user
      EventStaff.create!(event: @event, user: judge, role: "judge")
      post session_path, params: { session: { email_address: judge.email_address, password: "password123" } }
      send_to(@rita)
      assert_redirected_to organizer_root_url
      assert_equal 0, @event.event_invitations.count
    end

    test "opened as a page of its own it is whole" do
      post window_organizer_community_invitations_path, params: { players: @rita.id, event_id: @event.id }
      assert_response :success
      assert_select "head link[rel=stylesheet]"
      assert_select "[data-modal-card] form[data-community-send]"
    end
  end
end
