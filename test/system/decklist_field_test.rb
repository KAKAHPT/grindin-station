# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-05: on the public event page the decklist field (the You box of a registered player) was nearly the
# box's own grey and could not be seen. It is now a clearly lighter
# grey than its box, with a lighter edge.
class DecklistFieldTest < ApplicationSystemTestCase
  include SeenColour

  setup do
    @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                          state: :registration_open)
  end

  test "a registered player's decklist field stands out from the You box" do
    me = @tournament.event_participants.order(:created_at).first
    me.player.user.update!(password: "password123")
    use_phone_viewport
    sign_in_as(me.player.user)
    visit play_event_path(@tournament.slug)

    assert_lighter_field "[data-you]"
  end

  # The Registration box has no decklist field since 2026-12-10 (owner): the deck comes once registered.
  test "the Registration box has no decklist field" do
    use_phone_viewport
    sign_in_as(users(:organizer_user))
    visit play_event_path(@tournament.slug)

    assert_selector "[data-registration] form button", text: "Register"
    assert_no_selector "[data-registration] input[name='event_participant[decklist]']"
  end

  private

  def assert_lighter_field(box)
    field = "#{box} input[name='event_participant[decklist]']"
    assert_selector field
    assert_operator seen(field), :>=, seen(box) + 40, "the decklist field is not clearly lighter than #{box}"
  end
end
