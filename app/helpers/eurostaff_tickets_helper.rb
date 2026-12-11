# frozen_string_literal: true

module EurostaffTicketsHelper
  # A part of the total as the chart writes it: "25%", "12.5%", and "<1%" for a sliver.
  def euro_part(percent)
    return "0%" if percent.zero?
    return "<1%" if percent < 1

    "#{number_with_precision(percent, precision: 1, strip_insignificant_zeros: true)}%"
  end
end
