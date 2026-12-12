# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-12 (was beside the name since 2026-12-07): the name on its own line, the @handle under it a little
# smaller, the country under the handle, so long names and handles are read whole. The year buttons, the season menu
# and the count stay on one line at their own small size (other pages' fields are 16 px on a phone, not these).
class ProfileHeadFiltersPhoneTest < ApplicationSystemTestCase
  setup do
    user = User.create!(name: "Rita Grind", handle: "rita", email_address: "rita@example.com",
                        password: "password123", country: "PT")
    circuit = Circuit.create!(name: "cEDH PT Nationals 2026", event_organizer: event_organizers(:standard_organizer))
    [2026, 2027].each { |year| finished_event(user, circuit, year) }
  end

  test "on a phone the name, the handle under it and the country under that, the filters on one line" do
    use_phone_viewport
    visit profile_path("rita")

    tops = page.evaluate_script(<<~JS)
      (() => {
        const box = (el) => el.getBoundingClientRect();
        const mid = (el) => Math.round(box(el).top + box(el).height / 2);
        const name = document.querySelector("[data-profile-page] h1");
        const handle = document.querySelector("[data-profile-handle]");
        return { nameBottom: Math.round(box(name).bottom), handleTop: Math.round(box(handle).top),
                 handleBottom: Math.round(box(handle).bottom),
                 country: Math.round(box(document.querySelector("[data-profile-country]")).top),
                 nameSize: parseFloat(getComputedStyle(name).fontSize),
                 handleSize: parseFloat(getComputedStyle(handle).fontSize),
                 tools: [...document.querySelector("[data-profile-tools]").children].map(mid) };
      })()
    JS
    assert_operator tops["handleTop"], :>=, tops["nameBottom"] - 1, "the handle is not under the name"
    assert_operator tops["country"], :>=, tops["handleBottom"] - 1, "the country is not under the handle"
    assert_operator tops["handleSize"], :<, tops["nameSize"], "the handle is not smaller than the name"
    assert_equal 3, tops["tools"].size
    assert_operator tops["tools"].max - tops["tools"].min, :<=, 4, "the filters wrap onto a second line"
    season = "getComputedStyle(document.querySelector('[data-profile-tools] select')).fontSize"
    assert_equal "13px", page.evaluate_script(season)
  end

  test "a long name and a long handle are read whole on a phone" do
    User.create!(name: "César Pescadinha Albuquerque", handle: "cesar-pescadinha-albuquerque",
                 email_address: "cesar@example.com", password: "password123", country: "PT")
    use_phone_viewport
    visit profile_path("cesar-pescadinha-albuquerque")

    ["[data-profile-page] h1", "[data-profile-handle]"].each do |selector|
      cut = page.evaluate_script("(el => el.scrollWidth > el.clientWidth)(document.querySelector('#{selector}'))")
      assert_not cut, "#{selector} is cut short"
    end
    assert_text "César Pescadinha Albuquerque"
    assert page.evaluate_script("document.documentElement.scrollWidth <= innerWidth"), "nothing scrolls sideways"
  end

  private

  def finished_event(user, circuit, year)
    event = TournamentBuilder.build(players: 3, organizer: event_organizers(:standard_organizer), state: :finished)
    event.event_participants.create!(player: user.player, accepted_terms: true)
    event.update_columns(start_time: Time.zone.local(year, 4, 11, 14), circuit_id: circuit.id) # rubocop:disable Rails/SkipsModelValidations
  end
end
