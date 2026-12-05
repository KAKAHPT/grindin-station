# frozen_string_literal: true

require "application_system_test_case"

# The card mosaic behind every page (.mosaic-bg::before). Owner, 2026-12-05: on a phone the cards no longer showed.
# The page edge's own colour (html.dark) had put the body's grey above the mosaic; the body now isolates, so the
# mosaic paints over the body's grey again. Phones show it a little stronger (option 2 of 4), wide screens as before.
class PageMosaicTest < ApplicationSystemTestCase
  MOSAIC = <<~JS
    (() => {
      const body = getComputedStyle(document.body), art = getComputedStyle(document.body, "::before");
      return [body.isolation, art.opacity];
    })()
  JS

  test "on a phone the card mosaic shows over the page grey, a little stronger" do
    use_phone_viewport
    visit events_path
    isolation, opacity = page.evaluate_script(MOSAIC)
    assert_equal "isolate", isolation, "the mosaic paints over the body's own grey"
    assert_in_delta 0.07, opacity.to_f, 0.001
  end

  test "on a wide screen the card mosaic shows as faint as before" do
    visit events_path
    isolation, opacity = page.evaluate_script(MOSAIC)
    assert_equal "isolate", isolation
    assert_in_delta 0.035, opacity.to_f, 0.001
  end
end
