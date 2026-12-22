# frozen_string_literal: true

require "application_system_test_case"

# A site admin on a phone and on a computer cancels an organizer's event and puts it back (owner, 2026-12-22).
class AdminEventControlTest < ApplicationSystemTestCase
  setup do
    @event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                     state: :registration_open)
    @event.update_columns(name: "Torneio de Natal com um nome mesmo muito comprido", country: "PO") # rubocop:disable Rails/SkipsModelValidations
  end

  test "correct, cancel and put back on a phone" do
    use_phone_viewport
    sign_in_as(users(:admin_user))
    visit admin_event_path(@event, locale: :pt)
    assert_no_sideways_scroll

    select "Portugal", from: "event[country]"
    click_button "Guardar"
    assert_text "Evento guardado."
    assert_equal "PT", @event.reload.country

    accept_confirm { click_button "Cancelar evento" }
    assert_text "Evento cancelado."
    assert_no_sideways_scroll

    accept_confirm { click_button "Repor o evento" }
    assert_text "O evento está de volta."
    assert @event.reload.registration_open?
  end

  private

  def assert_no_sideways_scroll
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=,
                    page.evaluate_script("window.innerWidth")
  end
end
