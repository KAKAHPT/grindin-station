# frozen_string_literal: true

module LogoHelper
  # A page shows several marks (shared/_mark) and each paints from its own gradients: gsm1, gsm2 … in the page's order,
  # the same on every draw, so a live refresh finds the same names.
  def next_mark_id
    Current.marks_drawn = Current.marks_drawn.to_i + 1
    "gsm#{Current.marks_drawn}"
  end
end
