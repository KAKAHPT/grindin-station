# frozen_string_literal: true

require "test_helper"

module Organizer
  # An organizer reads the e-mail only of who signed up or gave it to them (general review, 2026-12-22).
  class PlayerEmailPrivacyTest < ActionDispatch::IntegrationTest
    setup do
      post session_path,
           params: { session: { email_address: users(:organizer_user).email_address, password: "password123" } }
      @event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                       state: :registration_open)
      @guest = users(:player_one)
      @email = @guest.email_address
    end

    def invite(**) = post(organizer_tournament_invitations_path(@event, **), params: { player_id: @guest.player.id })

    def add_by_name
      post organizer_tournament_event_participants_path(@event),
           params: { mode: "name", event_participant: { player_id: @guest.player.id, accepted_terms: "1" } }
    end

    test "an invitation alone shows the e-mail masked, a player who signed up shows it whole" do
      invite
      get organizer_tournament_invitations_path(@event)
      assert_select "[data-invitations]", text: /#{Registrations::PlayerSearch.masked(@email)}/
      assert_no_match @email, response.body

      Registrations::Enroll.call(event: @event, player: @guest.player)
      get organizer_tournament_invitations_path(@event)
      assert_match @email, response.body
    end

    test "a private profile is invited only by who knows its e-mail" do
      @guest.update!(visibility: "private")

      assert_no_difference(-> { EventInvitation.count }) { invite }
      assert_difference(-> { EventInvitation.count }, 1) { invite(q: @email) }
    end

    test "a private profile's id is refused on Add player" do
      @guest.update!(visibility: "private")

      assert_no_difference(-> { EventParticipant.count }) { add_by_name }
      assert_response :unprocessable_content
    end

    test "the account picked after typing its whole e-mail comes in, private or not, with the e-mail" do
      @guest.update!(visibility: "private")

      post organizer_tournament_event_participants_path(@event),
           params: { mode: "email", event_participant: { player_id: @guest.player.id, player_email: @email.upcase,
                                                         accepted_terms: "1" } }

      assert_not @event.event_participants.find_by!(player: @guest.player).added_by_organizer?
      assert_includes Exports::Players.call(@event.reload), @email
    end

    test "another e-mail typed beside a private profile's id opens nothing" do
      @guest.update!(visibility: "private")

      assert_no_difference(-> { EventParticipant.count }) do
        post organizer_tournament_event_participants_path(@event),
             params: { mode: "email", event_participant: { player_id: @guest.player.id, accepted_terms: "1",
                                                           player_email: "other@example.com" } }
      end
      assert_response :unprocessable_content
    end

    test "an entry never changes to another player" do
      entry = @event.event_participants.create!(player_name: "Guest", accepted_terms: true)

      patch organizer_tournament_event_participant_path(@event, entry),
            params: { event_participant: { player_id: @guest.player.id, paid: true } }

      assert entry.reload.paid?
      assert_not_equal @guest.player, entry.player
    end

    test "an invited player added by name reads Registered, the e-mail still masked" do
      invite
      add_by_name
      get organizer_tournament_invitations_path(@event)

      assert_select "[data-invitation]", text: /#{I18n.t('invitations.registered')}/
      assert_no_match @email, response.body
    end

    test "a player only picked by name goes into the exports without the e-mail" do
      add_by_name
      entry = @event.event_participants.find_by!(player: @guest.player)
      assert entry.added_by_organizer?

      %w[players melee standings].each do |kind|
        csv = "Exports::#{kind.camelize}".constantize.call(@event.reload)
        assert_no_match @email, csv, kind
      end
      assert_includes Exports::Players.call(@event), @guest.name
    end

    test "a player who signed up keeps the e-mail in the exports" do
      Registrations::Enroll.call(event: @event, player: @guest.player)

      assert_includes Exports::Players.call(@event.reload), @email
    end
  end
end
