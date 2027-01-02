# frozen_string_literal: true

require "test_helper"

# The invited player's "I can't go" (2026-12-17): the invitation stays, marked declined, the organizers are told,
# and in a circuit's final the seat passes on to the next player of the standings.
class InvitationDeclineTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
  setup do
    @organizer = event_organizers(:standard_organizer)
    @tournament = TournamentBuilder.build(players: 4, organizer: @organizer, state: :registration_open)
    @tournament.update!(invitation_only: true)
    @user = users(:player_one)
    @player = @user.player || Player.create!(user: @user, name: @user.name)
    @invitation = @tournament.event_invitations.create!(user: @user, invited_by: users(:organizer_user))
  end

  def sign_in(user)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end

  def decline = patch decline_invitation_tournament_event_participants_path(@tournament)
  def page = play_event_path(@tournament.slug)

  def make_final
    circuit = circuits(:standard_circuit)
    circuit.update!(ending: "final", final_event: @tournament, final_spots: 3)
    circuit
  end

  # The organizer's notifications page: the notice's sentence and where it opens.
  def notice_link
    sign_in users(:organizer_user)
    get notifications_path
    css_select("a").find { |link| link.text.include?(@user.display_name) && link.text.include?(@tournament.name) }
  end

  test "an invited player sees I can't go beside Register while open, and alone once registration closes" do
    sign_in @user

    get page
    answer = decline_invitation_tournament_event_participants_path(@tournament)
    assert_select "[data-registration] form[action='#{answer}'] button[data-invitation-decline]", 1
    assert_select "[data-registration] form[action='#{tournament_event_participants_path(@tournament)}']", 1

    @tournament.update_columns(state: Tournament.states.fetch("registration_closed")) # rubocop:disable Rails/SkipsModelValidations
    get page
    assert_select "button[data-invitation-decline]", 1
    assert_select "[data-registration] form[action='#{tournament_event_participants_path(@tournament)}']", 0
  end

  test "I can't go marks the invitation, tells the organizers and the page says so" do
    sign_in @user

    assert_difference -> { Notification.where(kind: "invitation_declined").count }, 1 do
      decline
    end

    assert_redirected_to tournament_path(@tournament)
    assert_equal I18n.t("flash.bell.invitation_declined", event: @tournament.name), flash[:bell_notice]
    assert @invitation.reload.declined?
    assert_equal 1, AuditEvent.where(action: "invitation_declined", subject: @invitation).count
    get page
    assert_select "[data-invitation-declined]", text: I18n.t("invitations.you_declined")
    assert_select "[data-registration] form[action='#{tournament_event_participants_path(@tournament)}']", 0
    assert_select "button[data-invitation-decline]", 0
  end

  test "a declined player cannot register any more" do
    @invitation.update!(declined_at: Time.current)

    assert_raises(Registrations::NotInvited) do
      Registrations::Enroll.call(event: @tournament, player: @player)
    end
  end

  test "no invitation, or already registered: refused, nothing changes" do
    sign_in users(:player_two)
    decline
    assert_equal I18n.t("flash.alert.not_invited_now"), flash[:alert]

    sign_in @user
    EventParticipant.create!(event: @tournament, player: @player, accepted_terms: true)
    assert_no_difference -> { Notification.count } do
      decline
    end
    assert_equal I18n.t("flash.alert.not_invited_now"), flash[:alert]
    assert_not @invitation.reload.declined?
  end

  test "the organizer's Send again clears the answer" do
    @invitation.update!(declined_at: Time.current)
    sign_in users(:organizer_user)

    get organizer_tournament_invitations_path(@tournament)
    assert_select "[data-invitation='#{@invitation.id}'] .desk-word", text: I18n.t("invitations.declined")

    post organizer_tournament_invitations_path(@tournament), params: { player_id: @player.id }
    assert_not @invitation.reload.declined?
  end

  test "cancelling one's own place in a circuit's final declines the invitation and tells the organizers" do
    make_final
    entry = EventParticipant.create!(event: @tournament, player: @player, accepted_terms: true)
    sign_in @user

    assert_difference -> { Notification.where(kind: "invitation_declined").count }, 1 do
      delete tournament_event_participant_path(@tournament, entry)
    end
    assert @invitation.reload.declined?
  end

  test "who the judges wrote about gives the seat of the final back too, and the note stays" do
    make_final
    entry = EventParticipant.create!(event: @tournament, player: @player, accepted_terms: true)
    JudgeNotes::Add.call(event: @tournament, participant: entry, author: users(:organizer_user), body: "Late")
    @tournament.update_columns(state: Tournament.states.fetch("registration_closed")) # rubocop:disable Rails/SkipsModelValidations
    sign_in @user

    assert_difference -> { Notification.where(kind: "invitation_declined").count }, 1 do
      delete tournament_event_participant_path(@tournament, entry)
    end
    assert_predicate @invitation.reload, :declined?
    assert_predicate entry.reload, :dropped?
    assert_equal 1, entry.judge_notes.count
  end

  test "the same cancel in an invitation-only event that is no final keeps the invitation" do
    entry = EventParticipant.create!(event: @tournament, player: @player, accepted_terms: true)
    sign_in @user

    assert_no_difference -> { Notification.where(kind: "invitation_declined").count } do
      delete tournament_event_participant_path(@tournament, entry)
    end
    assert_not @invitation.reload.declined?
  end

  test "the notice names the player and the event and opens the final's list or the invitations" do
    Invitations::Decline.call(@invitation, by: @user)
    assert_equal organizer_tournament_invitations_path(@tournament), notice_link&.[]("href")

    circuit = make_final
    Notification.delete_all
    @invitation.update!(declined_at: nil)
    Invitations::Decline.call(@invitation, by: @user)
    assert_equal organizer_circuit_path(circuit, tab: "final", anchor: "circuit-final"), notice_link&.[]("href")
  end
end
