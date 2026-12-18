# frozen_string_literal: true

require "application_system_test_case"

# The card mosaic behind every page (.mosaic-bg::before). Owner, 2026-12-05: on a phone the cards no longer showed.
# The page edge's own colour (html.dark) had put the body's grey above the mosaic; the body now isolates, so the
# mosaic paints over the body's grey again. Phones show it a little stronger (option 2 of 4), wide screens as before.
# Owner, 2026-12-05: on an iPhone the cards moved a little while scrolling. Sized in % of the screen, the fixed layer
# grew and shrank as Safari's address bar folded, and its tilt turned around a moving centre; it is now sized in lvh
# (the screen with the bar folded away), which stays the same while the bar moves.
# New look (owner's pick E, 2026-12-12): the page ground is #1b1e22 and the mosaic shows at 0.06 on every screen.
# Owner, 2026-12-18: every page as under a dark glass, the mosaic at 0.04 and blurred (page_veil_test.rb).
class PageMosaicTest < ApplicationSystemTestCase
  MOSAIC = <<~JS
    (() => {
      const body = getComputedStyle(document.body), art = getComputedStyle(document.body, "::before");
      return [body.isolation, art.opacity];
    })()
  JS

  test "on a phone the card mosaic shows over the page ground at 0.04" do
    use_phone_viewport
    visit events_path
    isolation, opacity = page.evaluate_script(MOSAIC)
    assert_equal "isolate", isolation, "the mosaic paints over the body's own grey"
    assert_in_delta 0.04, opacity.to_f, 0.001
  end

  test "on a wide screen the card mosaic shows at 0.04 too" do
    visit events_path
    isolation, opacity = page.evaluate_script(MOSAIC)
    assert_equal "isolate", isolation
    assert_in_delta 0.04, opacity.to_f, 0.001
  end

  # Owner, 2026-12-16: the social feed had a plain ground, without the card mosaic of the other pages.
  test "the social feed has the card mosaic of the other pages, on a phone and a wide screen" do
    [[393, 852], [1280, 900]].each do |width, height|
      use_phone_viewport(width: width, height: height)
      visit feed_path
      assert_selector "[data-feed]"
      assert page.evaluate_script("document.body.classList.contains('mosaic-bg')"),
             "no mosaic behind the feed at #{width} px"
      isolation, opacity = page.evaluate_script(MOSAIC)
      assert_equal "isolate", isolation
      assert_in_delta 0.04, opacity.to_f, 0.001
    end
  end

  # Every declaration of a selector's rules, layers included, as "property: value" strings.
  SIZING = <<~JS
    (selector) => {
      const found = [];
      const walk = (rules) => [...rules].forEach((rule) => {
        if (rule.selectorText === selector) [...rule.style].forEach((p) => found.push(`${p}: ${rule.style.getPropertyValue(p)}`));
        if (rule.cssRules) walk(rule.cssRules);
      });
      [...document.styleSheets].forEach((sheet) => { try { walk(sheet.cssRules); } catch (e) {} });
      return found;
    }
  JS

  test "the fixed card layers do not follow the phone's address bar" do
    use_phone_viewport
    visit events_path
    [".mosaic-bg::before", ".feed-mosaic"].each do |selector|
      sizing = page.evaluate_script("(#{SIZING})(#{selector.to_json})")
      vertical = sizing.grep(/\A(top|bottom|height):/)
      assert vertical.any?, "#{selector} is sized"
      vertical.each { |d| assert_match(/lvh|\A(bottom: auto)/, d, "#{selector}: #{d} stays put while the bar moves") }
    end
  end
end
