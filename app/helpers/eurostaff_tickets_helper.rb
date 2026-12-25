# frozen_string_literal: true

module EurostaffTicketsHelper
  # A part of the total as the chart writes it: "25%", "12.5%", and "<1%" for a sliver.
  def euro_part(part)
    return "0%" if part.zero?
    return "<1%" if part < 1

    percent(part)
  end
end
