# frozen_string_literal: true

require "application_system_test_case"

# The Road to Euro cards fit every screen (owner, 2026-12-16): no sideways scroll, the button inside its card, the
# events table under the cards.
class OrganizerDashboardRoadTest < ApplicationSystemTestCase
  setup do
    @due = qualifier(:finished)
    @due.update_columns(road_due_at: 7.days.from_now, road_notified_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    @by_hand = qualifier(:registration_open)
    @by_hand.update_columns(start_time: 3.days.ago, end_time: 2.days.ago) # rubocop:disable Rails/SkipsModelValidations
    sign_in_as users(:organizer_user)
  end

  [[1440, 900], [390, 844], [360, 780]].each do |width, height|
    test "the cards fit at #{width} px" do
      if width < 640
        use_phone_viewport(width: width, height: height)
      else
        page.driver.browser.manage.window.resize_to(width, height)
      end
      visit organizer_root_path

      assert_selector "[data-road-due=due]"
      assert_selector "[data-road-due=by_hand]"
      fits = page.evaluate_script(<<~JS)
        (() => {
          const out = [document.documentElement.scrollWidth <= document.documentElement.clientWidth];
          for (const card of document.querySelectorAll("[data-road-due]")) {
            const box = card.getBoundingClientRect();
            const go = card.querySelector("[data-road-due-go]").getBoundingClientRect();
            out.push(go.left >= box.left - 0.5 && go.right <= box.right + 0.5 && go.bottom <= box.bottom + 0.5);
          }
          const last = [...document.querySelectorAll("[data-road-due]")].pop().getBoundingClientRect();
          out.push(document.querySelector("[data-dashboard-events]").getBoundingClientRect().top >= last.bottom);
          return out;
        })()
      JS
      assert(fits.all?, "fits at #{width}: #{fits.inspect}")
    end
  end

  # Owner, 2026-12-24: no gold edge on the card and no box round the days, a bare gold figure.
  test "the cards are plain glass, the days a bare gold figure and by hand an amber word" do
    visit organizer_root_path
    assert_selector "[data-road-due]", count: 2
    looks = page.evaluate_script(<<~JS)
      [...document.querySelectorAll("[data-road-due]")].map((card) => {
        const left = getComputedStyle(card.querySelector(".rd-due-left"));
        return [getComputedStyle(card).backgroundImage, getComputedStyle(card, "::before").content, left.backgroundColor, left.boxShadow, left.color];
      })
    JS
    plain = ["none", "none", "rgba(0, 0, 0, 0)", "none"]
    assert_equal [[*plain, "rgb(233, 213, 140)"], [*plain, "rgb(251, 191, 36)"]], looks
  end

  private

  def qualifier(state)
    event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: state)
    event.update_column(:road_ticket_count, 2) # rubocop:disable Rails/SkipsModelValidations
    event
  end
end
