# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-13: on a computer the circuit's Next events boxes showed "12 of 256 registered" past the box's edge.
# The players count and View event stay inside the box, side by side, in every language, on the circuit page (the
# smaller boxes). /events' featured row has no View event since 2026-12-24: there the count stays inside the box, no
# tag repeats the title, and a long name shows whole on two lines.
class FeatCardCountFitsTest < ApplicationSystemTestCase
  FIT = <<~JS
    return [...document.querySelectorAll(arguments[0] + " .feat-card")].map((card) => {
      const box = card.getBoundingClientRect();
      const body = card.querySelector(".feat-card-body").getBoundingClientRect();
      const count = card.querySelector(".feat-card-count").getBoundingClientRect();
      const view = card.querySelector(".feat-card-view")?.getBoundingClientRect() || { left: count.right, right: count.right };
      // The row may shrink the side boxes with a scale: the padding is read unscaled, so scale it like the boxes.
      const pad = parseFloat(getComputedStyle(card.querySelector(".feat-card-body")).paddingRight) * (box.width / card.offsetWidth);
      return { inside: count.left >= box.left && view.right <= body.right - pad + 0.5 && view.right <= box.right,
               apart: count.right <= view.left, text: card.querySelector(".feat-card-count").textContent.trim(),
               where: [box.left, box.right, body.right, pad, count.left, count.right, view.left, view.right].map(Math.round).join(" ") };
    });
  JS

  setup do
    @organizer = event_organizers(:standard_organizer)
    @circuit = circuits(:standard_circuit)
    @circuit.update!(event_organizer: @organizer)
    starts = 2.weeks.from_now.change(hour: 10)
    @event = Tournament.create!(name: "Stage Two of the Long Circuit", event_organizer: @organizer, circuit: @circuit,
                                state: :draft, start_time: starts, end_time: starts + 8.hours,
                                address: "Rua Um, Porto", maximum_participants: 256)
    @event.update_columns(state: Tournament.states[:registration_open], featured: true) # rubocop:disable Rails/SkipsModelValidations
    128.times do |i|
      guest = Player.create!(guest_name: "Guest #{i}", key: "guest-fit-#{i}")
      @event.event_participants.create!(player: guest, accepted_terms: true)
    end
    page.driver.browser.manage.window.resize_to(1280, 900)
  end

  test "the count and View event stay inside the circuit's Next events boxes" do
    %w[en pt es].each do |locale|
      visit circuit_path(@circuit, locale: locale)
      assert_selector "[data-circuit-coming] .feat-card"
      check("[data-circuit-coming]", locale)
    end
  end

  test "the count stays inside /events' featured boxes" do
    %w[en pt es].each do |locale|
      visit events_path(locale: locale)
      assert_selector "[data-feat-row] .feat-card"
      check("[data-feat-row]", locale)
      # The number says what it is (owner, 2026-12-23).
      assert_equal "128/256 #{locale == 'en' ? 'registered' : 'inscritos'}",
                   find("[data-feat-card='#{@event.slug}'] [data-feat-count]", match: :first)[:textContent].squish
    end
  end

  test "/events' featured boxes show the whole name on two lines, without a tag, a button or the usual format" do
    visit events_path
    card = find("[data-feat-card='#{@event.slug}']", match: :first)
    assert_no_selector "[data-feat-row] :is(.feat-card-chip, .feat-card-view)"
    assert_equal "Porto", card.find(".feat-card-meta")[:textContent].squish
    name = page.evaluate_script(<<~JS)
      (() => { const n = document.querySelector("[data-feat-row] .feat-card-name");
               return { cut: n.scrollWidth > n.clientWidth || n.scrollHeight > n.clientHeight + 1,
                        lines: Math.round(n.clientHeight / parseFloat(getComputedStyle(n).lineHeight)) }; })()
    JS
    assert_equal({ "cut" => false, "lines" => 2 }, name)
  end

  private

  def check(scope, locale)
    cards = page.execute_script(FIT, scope)
    assert_predicate cards, :any?
    cards.each do |card|
      assert card["inside"], "#{locale}: #{card['text']} leaves the box (#{card['where']})"
      assert card["apart"], "#{locale}: #{card['text']} runs into View event"
      assert_includes card["text"], "128"
    end
  end
end
