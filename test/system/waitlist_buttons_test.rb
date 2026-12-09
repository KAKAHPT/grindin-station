# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-09: the waiting list's buttons (Send invite, Add to bracket, Remove and the Add the first N one) are
# all the same size, on a phone and on a computer.
class WaitlistButtonsTest < ApplicationSystemTestCase
  setup do
    @tournament = TournamentBuilder.build(players: 6, organizer: event_organizers(:standard_organizer),
                                          state: :registration_open)
    @tournament.event_participants.order(:id).last(2).each.with_index(1) do |entry, position|
      entry.update!(waitlisted: true, waitlist_position: position)
    end
    user = User.create!(name: "Org", email_address: "org-#{SecureRandom.hex(3)}@example.com", password: "password123")
    EventStaff.create!(event: @tournament, user: user, role: "organizer")
    sign_in_as(user)
  end

  test "every waiting list button has the same width and height, phone and computer" do
    [false, true].each do |phone|
      use_phone_viewport if phone
      visit organizer_tournament_event_participants_path(@tournament, layout: "application")
      assert_selector "[data-waitlist] [data-waitlist-add]", count: 2

      sizes = page.evaluate_script(<<~JS)
        [...document.querySelectorAll("[data-waitlist] form button")]
          .map((b) => { const r = b.getBoundingClientRect(); return [Math.round(r.width), Math.round(r.height)]; })
      JS
      assert_equal 7, sizes.size, "two rows of three buttons and Add the first N"
      assert_equal 1, sizes.uniq.size, "#{phone ? 'phone' : 'computer'}: #{sizes.inspect}"
    end
  end
end
