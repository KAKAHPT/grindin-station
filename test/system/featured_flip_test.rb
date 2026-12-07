# frozen_string_literal: true

require "application_system_test_case"

# On a computer the featured boxes on /events turn over by themselves, one after the other (owner's option B of four,
# 2026-12-06): every 3 seconds the next box turns to its back (date and time, city, format and structure, players
# registered, View event) while the one before turns back to its front. A box under the mouse turns to its back and
# stays there. Phones keep the sideways strip without turning; nothing turns for reduced motion.
class FeaturedFlipTest < ApplicationSystemTestCase
  setup do
    @events =
      Array.new(3) do |index|
        starts = (index + 1).days.from_now.change(hour: 10)
        event = Tournament.create!(name: "Star #{index}", event_organizer: event_organizers(:standard_organizer),
                                   state: :draft, start_time: starts, end_time: starts + 1.day,
                                   address: "Rua Um, Porto", swiss_rounds_count: 5, top_cut_size: 16)
        event.update_columns(state: Tournament.states[:registration_open], featured: true) # rubocop:disable Rails/SkipsModelValidations
        event
      end
  end

  test "on a computer the boxes turn over one after the other and show the event's details" do
    visit events_path
    assert_equal %w[front front front], sides

    page.document.synchronize(5) { raise Capybara::ExpectationNotMet unless sides.count("back") == 1 }
    first_back = sides.index("back")
    back = find("[data-featured-event='#{@events[first_back].slug}'] [data-feat-back]")
    assert_text_in back, I18n.l(@events[first_back].start_time, format: I18n.t("play.events.time_format"))
    assert_text_in back, "Porto"
    assert_text_in back, "5 Swiss rounds"
    assert_text_in back, "Top 16"
    assert_text_in back, I18n.t("landing.upcoming.enrolled")
    assert back.has_link?(I18n.t("landing.upcoming.view"), href: play_event_path(@events[first_back].slug))

    page.document.synchronize(5) do
      raise Capybara::ExpectationNotMet unless sides.count("back") == 1 && sides.index("back") != first_back
    end
  end

  test "a box under the mouse turns to its back and stays there" do
    visit events_path
    find("[data-featured-event='#{@events[2].slug}']").hover
    page.document.synchronize(3) { raise Capybara::ExpectationNotMet unless sides[2] == "back" }
    sleep 3.5
    assert_equal "back", sides[2]
  end

  # The turn squeezed the box to its edge, so a mouse near the side was no longer over it: the box turned back, grew
  # under the mouse again and turned over again, shaking (owner, 2026-12-06). One turn in, one turn out.
  test "a box under the mouse near its side turns once, and once back when the mouse leaves" do
    visit events_path
    box = find("[data-featured-event='#{@events[2].slug}']")
    page.execute_script(<<~JS, box)
      window.__featTurns = [];
      new MutationObserver(() => window.__featTurns.push(arguments[0].dataset.featSide))
        .observe(arguments[0], { attributes: true, attributeFilter: ["data-feat-side"] });
    JS
    page.driver.browser.action.move_to(box.native, -110, 0).perform
    sleep 1.5
    assert_equal %w[back], page.evaluate_script("window.__featTurns")

    page.driver.browser.action.move_to(find("h1").native).perform
    sleep 1.5
    assert_equal %w[back front], page.evaluate_script("window.__featTurns")
  end

  # Owner, 2026-12-07: on a computer the boxes are one and a half times the size they were (260 px wide, a 56 px
  # picture, 13 px name; twice was too big); on a phone they stay as they were.
  test "on a computer the boxes are bigger, on a phone they keep their size" do
    visit events_path
    assert_equal({ "width" => 390, "picture" => 84, "name" => "18px" }, box_sizes)

    use_phone_viewport(width: 390, height: 844)
    visit events_path
    assert_equal({ "picture" => 56, "name" => "13px" }, box_sizes.except("width"))
  end

  # Owner, 2026-12-07: a box turned to its back has a soft gold line around it, with a little glow; back on its
  # front the line is grey again.
  test "a turned box has a gold line around it, a box on its front does not" do
    visit events_path
    page.document.synchronize(5) { raise Capybara::ExpectationNotMet unless sides.count("back") == 1 }
    sleep 0.8 # the line eases in

    colours = page.evaluate_script("[...document.querySelectorAll('[data-featured-strip] .lp-feat-mini')]" \
                                   ".map((box) => getComputedStyle(box).borderTopColor)")
    turned = sides.index("back")
    assert_equal "rgba(242, 201, 76, 0.55)", colours[turned]
    assert_equal ["rgb(95, 103, 113)"], (colours - [colours[turned]]).uniq
  end

  test "on a phone the boxes do not turn" do
    use_phone_viewport(width: 390, height: 844)
    visit events_path
    sleep 4
    assert_equal %w[front front front], sides
  end

  private

  def box_sizes
    assert_selector "[data-featured-strip] .lp-feat-mini"
    page.evaluate_script(<<~JS)
      (() => {
        const box = document.querySelector("[data-featured-strip] .lp-feat-mini");
        return { width: Math.round(box.getBoundingClientRect().width),
                 picture: Math.round(box.querySelector("img").getBoundingClientRect().width),
                 name: getComputedStyle(box.querySelector("h3")).fontSize };
      })()
    JS
  end

  def sides
    page.evaluate_script("[...document.querySelectorAll('[data-featured-strip] .lp-feat-mini')]" \
                         ".map((box) => box.dataset.featSide || 'front')")
  end

  def assert_text_in(node, text)
    assert_includes node.text(:all), text
  end
end
