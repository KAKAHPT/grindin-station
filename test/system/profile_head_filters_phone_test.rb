# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-07: on a phone the @handle sits beside the name, the country under them; the year buttons, the season
# menu and the count stay on one line at their own small size (other pages' fields are 16 px on a phone, not these).
class ProfileHeadFiltersPhoneTest < ApplicationSystemTestCase
  setup do
    user = User.create!(name: "Rita Grind", handle: "rita", email_address: "rita@example.com",
                        password: "password123", country: "PT")
    circuit = Circuit.create!(name: "cEDH PT Nationals 2026", event_organizer: event_organizers(:standard_organizer))
    [2026, 2027].each { |year| finished_event(user, circuit, year) }
  end

  test "on a phone the handle sits beside the name and the filters stay on one line" do
    use_phone_viewport
    visit profile_path("rita")

    tops = page.evaluate_script(<<~JS)
      (() => {
        const box = (el) => el.getBoundingClientRect();
        const mid = (el) => Math.round(box(el).top + box(el).height / 2);
        const name = document.querySelector("[data-profile-page] h1");
        return { name: mid(name), handle: mid(document.querySelector("[data-profile-handle]")),
                 nameBottom: Math.round(box(name).bottom),
                 country: Math.round(box(document.querySelector("[data-profile-country]")).top),
                 tools: [...document.querySelector("[data-profile-tools]").children].map(mid) };
      })()
    JS
    assert_in_delta tops["name"], tops["handle"], 4, "the handle is not beside the name"
    assert_operator tops["country"], :>=, tops["nameBottom"] - 1, "the country is not under the name"
    assert_equal 3, tops["tools"].size
    assert_operator tops["tools"].max - tops["tools"].min, :<=, 4, "the filters wrap onto a second line"
    season = "getComputedStyle(document.querySelector('[data-profile-tools] select')).fontSize"
    assert_equal "13px", page.evaluate_script(season)
  end

  private

  def finished_event(user, circuit, year)
    event = TournamentBuilder.build(players: 3, organizer: event_organizers(:standard_organizer), state: :finished)
    event.event_participants.create!(player: user.player, accepted_terms: true)
    event.update_columns(start_time: Time.zone.local(year, 4, 11, 14), circuit_id: circuit.id) # rubocop:disable Rails/SkipsModelValidations
  end
end
