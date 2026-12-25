# frozen_string_literal: true

# On or off is the same switch everywhere (owner, 2026-12-25), CSS .switch. In a form it is a check box with class
# "switch" (switch_row draws it with its words); a page that changes the thing at once uses switch_button. A box that is
# not on or off (accepting rules, picking several from a list, removing a picture) stays a tick box.
module SwitchHelper
  # Sends the change at one press, with no question: a second press takes it back. The label is what a screen reader
  # says; path already carries where the switch goes.
  def switch_button(on, path, label:, params: {}, data: {})
    button_to path, method: :patch, params: params, class: "switch", form_class: "inline-flex", role: "switch",
                    "aria-checked": on ? true : false, "aria-label": label, title: label, data: data do
      ""
    end
  end

  # A form's switch: the words at the left, the switch at the right, the help under the words. box is the check box.
  def switch_row(box, text, help: nil, bold: false, data: {})
    tag.label(class: "switch-row", data: data) do
      tag.span(class: "min-w-0") do
        tag.span(text, class: ("font-semibold" if bold)) + (tag.span(help, class: "form-help block") if help)
      end + box
    end
  end
end
