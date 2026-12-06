# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-06: on a computer How it works showed only the phone. A computer now plays the film of the laptop
# and the phone side by side; a phone plays only the phone's. The organizer button swaps in the organizer's film of
# the same kind.
class HomeTourFilmsTest < ApplicationSystemTestCase
  SRC = "[...document.querySelectorAll('[data-home-tour] video')].filter((v) => !v.hidden).map((v) => v.currentSrc)"

  test "a computer gets the laptop and the phone, the organizer's too" do
    visit root_path
    assert_selector "[data-home-tour] video[data-side=player]"
    assert_film "how-it-works-player-desk.mp4"
    width = page.evaluate_script("document.querySelector('[data-home-tour] video').getBoundingClientRect().width")
    assert_operator width, :>, 700, "the computer's film is wide"

    click_button "Organizer mode"
    assert_film "how-it-works-organizer-desk.mp4"
  end

  test "a phone gets only the phone" do
    use_phone_viewport
    visit root_path
    assert_selector "[data-home-tour] video[data-side=player]"
    assert_film "how-it-works-player.mp4"

    click_button "Organizer mode"
    assert_film "how-it-works-organizer.mp4"
  end

  private

  def assert_film(name)
    wait_for_film
    films = page.evaluate_script(SRC)
    assert_equal 1, films.size
    assert films.first.end_with?("/videos/#{name}"), "#{films.first} should be #{name}"
  end

  # The browser picks the source when the film starts loading, a moment after the page or the button.
  def wait_for_film
    Timeout.timeout(5) { sleep 0.1 until page.evaluate_script(SRC).all?(&:present?) }
  end
end
