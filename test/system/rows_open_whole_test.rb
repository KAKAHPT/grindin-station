# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-24 (points 21 to 23): a row or card opens its page from anywhere, not only from the name, and what has
# its own click (Register, the bookmark, the organizer, Edit, a menu) stays above the link laid over it.
class RowsOpenWholeTest < ApplicationSystemTestCase
  # What a click reaches at a place of the box (fractions of its width and height): the address of the link there.
  AT = <<~JS
    ((box, x, y) => {
      box.scrollIntoView({ block: "center" });
      const r = box.getBoundingClientRect();
      const link = document.elementFromPoint(r.left + r.width * x, r.top + r.height * y)?.closest("a");
      return link && new URL(link.href).pathname;
    })(arguments[0], arguments[1], arguments[2])
  JS

  # Whether a click in the middle of the element reaches the element itself.
  REACHED = <<~JS
    ((el) => {
      el.scrollIntoView({ block: "center" });
      const r = el.getBoundingClientRect();
      return el.contains(document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2));
    })(arguments[0])
  JS

  setup do
    @organizer = event_organizers(:standard_organizer)
    @event = TournamentBuilder.build(players: 4, organizer: @organizer, state: :registration_open)
  end

  teardown { page.driver.browser.manage.window.resize_to(1280, 960) }

  { "a computer" => nil, "a phone" => { width: 390, height: 844 } }.each do |name, size|
    test "an Events list row opens the event from anywhere on #{name}" do
      sign_in_as users(:player_one)
      use_phone_viewport(**size) if size
      visit events_path(view: "list")
      row = find("[data-event-row][data-upcoming-event='#{@event.slug}']")

      assert_opens play_event_path(@event.slug), row, [[0.5, 0.97], [0.98, 0.5], [0.02, 0.5]]
      assert_reached row, "[data-register]", ".save-btn"
    end
  end

  test "an organizer's card opens their page from anywhere, and the next event keeps its own link" do
    @organizer.user.update!(handle: "the-organizer")
    visit organizers_path
    card = find("[data-organizer='the-organizer']")

    assert_opens organizer_profile_path("the-organizer"), card, [[0.02, 0.1], [0.5, 0.95], [0.97, 0.5]]
    assert_reached card, "[data-organizer-next] a"
  end

  private

  def assert_opens(path, box, places)
    places.each { |x, y| assert_equal path, page.evaluate_script(AT, box, x, y), "at #{x}, #{y}" }
  end

  def assert_reached(box, *selectors)
    selectors.each do |selector|
      assert page.evaluate_script(REACHED, box.find(selector, match: :first)), "#{selector} is under the row's link"
    end
  end
end
