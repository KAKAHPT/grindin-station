# frozen_string_literal: true

require "application_system_test_case"

# Owner on a phone, 2026-12-13: New circuit still had the old light fields; it wears the event forms' look (About's
# glass card, dark glass fields with white letters), opened as a page or in the pop-up, New and Edit alike.
class CircuitFormLookTest < ApplicationSystemTestCase
  LOOK = <<~JS
    (() => {
      const card = document.querySelector("[data-modal-card]");
      const field = card.querySelector("input[name='circuit[name]']");
      const css = (el) => getComputedStyle(el);
      return { form: card.hasAttribute("data-event-form"), card: css(card).backgroundColor,
               body: css(card.querySelector("[data-modal-body]")).backgroundColor,
               field: css(field).backgroundColor, text: css(field).color,
               label: css(card.querySelector("label")).color };
    })()
  JS

  EXPECTED = { "form" => true, "card" => "rgba(30, 34, 39, 0.82)", "body" => "rgba(0, 0, 0, 0)",
               "field" => "rgba(255, 255, 255, 0.06)", "text" => "rgb(255, 255, 255)",
               "label" => "rgb(255, 255, 255)" }.freeze

  setup { sign_in_as(users(:organizer_user)) }

  test "New circuit on a phone wears the event forms' look" do
    use_phone_viewport(width: 390, height: 844)
    visit new_organizer_circuit_path
    assert_selector "input[name='circuit[name]']"
    assert_equal EXPECTED, page.evaluate_script(LOOK)
  end

  test "Edit circuit on a computer wears it too" do
    circuit = Circuit.create!(name: "Liga Norte", event_organizer: users(:organizer_user).event_organizer)
    page.driver.browser.manage.window.resize_to(1280, 900)
    visit edit_organizer_circuit_path(circuit)
    assert_selector "input[name='circuit[name]']"
    assert_equal EXPECTED, page.evaluate_script(LOOK)
  end
end
