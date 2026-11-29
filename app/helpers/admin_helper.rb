# frozen_string_literal: true

# The /admin pages: the sparkline and the compact audit details.
module AdminHelper
  # Inline SVG polyline of values (oldest first), scaled to the box; no axes. The stroke is the text colour.
  def sparkline(values, width: 120, height: 28)
    tag.svg(class: "sparkline text-accent", viewBox: "0 0 #{width} #{height}", preserveAspectRatio: "none",
            "aria-hidden": true) do
      tag.polyline(points: sparkline_points(values, width, height), fill: "none", stroke: "currentColor",
                   "stroke-width": 1.5, "vector-effect": "non-scaling-stroke")
    end
  end

  # Admin tables tell an event's state by the colour of the word alone: green while registration is open,
  # orange once it closed, blue while it is being played, grey when over, red when canceled.
  STATE_COLOURS = {
    draft: "text-muted", registration_open: "text-ok", registration_closed: "text-orange",
    swiss: "text-info", single_elimination: "text-info", play: "text-info", finals: "text-info",
    closing: "text-orange", closed: "text-orange", finished: "text-muted", canceled: "text-danger"
  }.with_indifferent_access.freeze

  def admin_state(state)
    colour = STATE_COLOURS.fetch(state)
    tag.span t("admin.states.#{state}"), class: "whitespace-nowrap text-[12px] font-semibold #{colour}",
                                         data: { state: state }
  end

  # An audit action that records something going wrong (a failed sign-in, a rate limit) shows red, the rest green.
  def audit_action_tone(action) = action.end_with?("failed", "limited") ? :danger : :ok

  # "key: value, key: value" from an audit row's data.
  def audit_details(data)
    data.to_h.map { |key, value| "#{key}: #{value}" }.join(", ")
  end

  private

  def sparkline_points(values, width, height)
    step = values.size > 1 ? width.to_f / (values.size - 1) : 0
    sparkline_ys(values, height).each_with_index.map { |y, i| "#{(i * step).round(1)},#{y}" }.join(" ")
  end

  # SVG y of each value: 0 at the bottom (height), the largest at the top (0).
  def sparkline_ys(values, height)
    y_scale = height / [values.max.to_i, 1].max.to_f
    values.map { |value| (height - (value * y_scale)).round(1) }
  end
end
