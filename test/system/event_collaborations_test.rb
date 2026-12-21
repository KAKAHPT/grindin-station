# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-21: the host invites another organization from the event's Staff, the organization accepts from
# Organize together, and the public event shows it under With. On a phone nothing scrolls sideways, also with a long
# organization name.
class EventCollaborationsSystemTest < ApplicationSystemTestCase
  include Collaborators

  NO_SIDEWAYS = "document.documentElement.scrollWidth > window.innerWidth"
  INVITE_WIDTH = "document.querySelector('[data-collab-invite]').getBoundingClientRect().width"

  setup do
    @host = users(:organizer_user)
    @event = TournamentBuilder.build(players: 4, organizer: @host.event_organizer, state: :registration_open)
    @guest = other_organizer(name: "Associação Cultural de Jogos de Cartas do Grande Porto e Arredores")
  end

  [[390, 844], [360, 740], [1280, 900]].each do |width, height|
    test "#{width}: invite, accept, shown on the event" do
      page.driver.browser.manage.window.resize_to(width, height)
      sign_in_as(@host)
      visit organizer_tournament_staff_index_path(@event)
      invite_width = page.evaluate_script(INVITE_WIDTH)
      assert_operator invite_width, :<, 160, "Invite is as wide as the card (owner: too wide)"
      within("[data-collaborations]") do
        fill_in "collaboration[organizer]", with: @guest.name
        assert_checked_field "collaboration[give_access]"
        click_on I18n.t("organizer.collaborations.invite")
      end
      assert_selector "[data-collab-row][data-state=pending]"
      assert_equal false, page.evaluate_script(NO_SIDEWAYS)

      sign_out_and_in(@guest.user)
      visit organizer_collaborations_path
      assert_equal false, page.evaluate_script(NO_SIDEWAYS)
      click_on I18n.t("organizer.collaborations.accept")
      assert_selector "[data-collab-current]"

      visit play_event_path(@event.slug)
      assert_selector "[data-event-collaborators] [data-collaborator]", text: @guest.name[0, 20]
      assert_equal false, page.evaluate_script(NO_SIDEWAYS)
    end
  end

  def sign_out_and_in(user)
    Capybara.reset_session!
    sign_in_as(user)
  end
end
