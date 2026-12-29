# frozen_string_literal: true

require "test_helper"

module Organizer
  # On an event's Staff (tournament page, league tab) the owner invites another organization by
  # its name to organize the event together; the organization answers on Organizer mode → Organize together (the
  # bell opens it); accepted, it shows on the public event beside the host and the event on its organizer page.
  class EventCollaborationsTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
    include Collaborators

    setup do
      @host = event_organizers(:standard_organizer)
      @event = TournamentBuilder.build(players: 4, organizer: @host, state: :registration_open)
      @guest = other_organizer
    end

    def sign_in(user)
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end

    def invite(path = organizer_tournament_collaborations_path(@event), name: @guest.name, access: "1")
      post path, params: { collaboration: { organizer: name, give_access: access } }
    end

    test "the Staff page has the section; the owner invites by name and sees it waiting" do
      sign_in @host.user
      get organizer_tournament_staff_index_path(@event)

      assert_select "[data-collaborations] form[action=?]", organizer_tournament_collaborations_path(@event) do
        assert_select "input[name='collaboration[give_access]'][type=checkbox][checked]"
        assert_select "input[type=hidden][name='collaboration[organizer_id]']"
      end
      offered = JSON.parse(css_select("[data-collaborations] .pk").first["data-people-picker-items-value"])
      assert_includes offered.map { |row| row.values_at("id", "name") }, [@guest.id, @guest.name]
      assert_not_includes offered.pluck("id"), @host.id

      invite

      assert_redirected_to organizer_tournament_staff_index_path(@event)
      follow_redirect!
      assert_select "[data-collab-row][data-state=pending]", text: /#{Regexp.escape(@guest.name)}/
    end

    test "the organization picked from the list is invited by its id, whatever was typed; one off the site is not" do
      sign_in @host.user
      picked = { organizer: "loj", organizer_id: @guest.id, give_access: "1" }
      @guest.update!(suspended_at: Time.current)
      post organizer_tournament_collaborations_path(@event), params: { collaboration: picked }
      assert_not EventCollaboration.exists?

      @guest.update!(suspended_at: nil)
      post organizer_tournament_collaborations_path(@event), params: { collaboration: picked }
      assert_equal @guest, @event.event_collaborations.sole.event_organizer
    end

    test "a name nobody has, or the host's own, comes back as an alert" do
      sign_in @host.user
      invite(name: "Nobody at all")

      assert_equal I18n.t("organizer.collaborations.refused.not_found"), flash[:alert]
      invite(name: @host.name)

      assert_equal I18n.t("organizer.collaborations.refused.self"), flash[:alert]
      assert_not EventCollaboration.exists?
    end

    test "only the owner invites or removes" do
      staff = User.create!(name: "Staff", email_address: "staff-#{SecureRandom.hex(3)}@example.com",
                           password: "password123")
      @event.event_staff.create!(user: staff, role: "organizer")
      sign_in staff
      invite

      assert_not EventCollaboration.exists?
    end

    test "the organization accepts from Organize together; the event shows it" do
      sign_in @host.user
      invite
      collab = EventCollaboration.sole
      delete session_path

      sign_in @guest.user
      get organizer_collaborations_path

      assert_select "[data-collab-invite='#{collab.id}']", text: /#{Regexp.escape(@event.name)}/
      patch accept_organizer_collaboration_path(collab)

      assert_predicate collab.reload, :accepted?
      get organizer_collaborations_path
      assert_select "[data-collab-current='#{collab.id}'] form[action=?]", leave_organizer_collaboration_path(collab)

      get play_event_path(@event.slug)
      assert_select "[data-event-collaborators] [data-collaborator]", text: /#{Regexp.escape(@guest.name)}/
      get organizer_profile_path(@guest.user.handle)
      assert_select "a[href*='#{@event.slug}']"
    end

    test "another organization cannot answer someone else's invitation" do
      sign_in @host.user
      invite
      collab = EventCollaboration.sole
      delete session_path

      sign_in other_organizer(name: "Outra").user
      patch accept_organizer_collaboration_path(collab)

      assert_response :not_found
      assert_predicate collab.reload, :pending?
    end

    test "the owner removes it from the league's Staff tab" do
      league = LeagueBuilder.build(players: 2, organizer: @host)
      sign_in @host.user
      get organizer_league_path(league, tab: "staff")
      assert_select "[data-collaborations] form[action=?]", organizer_league_collaborations_path(league)

      invite(organizer_league_collaborations_path(league), access: "0")
      collab = league.event_collaborations.sole

      assert_redirected_to organizer_league_path(league, tab: "staff")
      assert_not collab.give_access?
      delete organizer_league_collaboration_path(league, collab)

      assert_predicate collab.reload, :ended?
    end

    test "the bell's line names both and opens Organize together" do
      sign_in @host.user
      invite
      delete session_path

      sign_in @guest.user
      get notifications_path

      line = /#{Regexp.escape(@host.name)}.*#{Regexp.escape(@event.name)}/
      assert_select "a[href=?]", organizer_collaborations_path, text: line
    end
  end
end
