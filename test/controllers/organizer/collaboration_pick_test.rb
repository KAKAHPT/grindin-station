# frozen_string_literal: true

require "test_helper"

module Organizer
  class CollaborationPickTest < ActionDispatch::IntegrationTest
    include Collaborators

    setup do
      @host = event_organizers(:standard_organizer)
      @event = TournamentBuilder.build(players: 4, organizer: @host, state: :registration_open)
      @guest = other_organizer
    end

    def sign_in(user)
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end

    def invite(name:, access:)
      post organizer_tournament_collaborations_path(@event),
           params: { collaboration: { organizer: name, give_access: access } }
    end

    # Owner on staging, 2026-12-21: picking an organization from the list answered "No active organization has that
    # name"; only its @handle worked. Whatever the list offers must be found, spaces and capitals aside.
    test "every name the list offers is found, with or without organizer access" do
      bare = other_organizer
      bare.update!(name: nil)
      bare.user.update_column(:name, "  Ana   Lopes ") # rubocop:disable Rails/SkipsModelValidations -- an old name
      spaced = other_organizer
      spaced.update_column(:name, "Loja\u00A0Dragão Ávila") # rubocop:disable Rails/SkipsModelValidations
      sign_in @host.user
      get organizer_tournament_staff_index_path(@event)
      offered = css_select("datalist option").pluck("value")

      [bare, spaced, @guest].each do |organizer|
        picked = offered.find { |value| value.squish.casecmp?(organizer.name.squish) } || organizer.name
        invite(name: picked, access: "0")

        assert_nil flash[:alert], "#{picked.inspect} was not found"
        assert @event.event_collaborations.exists?(event_organizer: organizer, give_access: false)
      end
    end
  end
end
