# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-24: a request's history in Eurostaff is plain lines with a hairline between them, no boxes and no
# coloured bars; the first words are green when it was accepted and red when it was sent back.
class EurostaffThreadLookTest < ApplicationSystemTestCase
  include EuroCircuit

  test "the history has no boxes and no bars, on a computer and on a phone" do
    role = euro_country_to(users(:player_two), country: "ES")
    entry = euro_accepted(role, tickets: 2)
    entry.update!(state: "with_final")
    %w[submitted sent_back accepted].each do |kind|
      entry.messages.create!(author: users(:player_two), kind: kind, body: "Our yearly open.", role_kind: "country_to",
                             role_place: "ES")
    end
    sign_in_as users(:player_two)

    [[1440, 900], [390, 844]].each do |width, height|
      use_phone_viewport(width: width, height: height)
      visit eurostaff_events_path
      assert_selector "[data-euro-thread] p", minimum: 3, visible: :all
      looks = page.evaluate_script(<<~JS)
        [...document.querySelectorAll("[data-euro-thread] p")].map((line) => {
          const own = getComputedStyle(line);
          return [own.backgroundColor, own.boxShadow, own.borderTopWidth, getComputedStyle(line.querySelector("b")).color] })
      JS
      assert_equal([["rgba(0, 0, 0, 0)", "none"]], looks.map { |look| look.first(2) }.uniq)
      assert_equal %w[0px 1px 1px], looks.pluck(2)
      assert_equal ["rgb(223, 227, 232)", "rgb(252, 165, 165)", "rgb(134, 239, 172)"], looks.pluck(3)
    end
  end
end
