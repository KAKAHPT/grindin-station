# frozen_string_literal: true

# The /admin pages: the sparkline and the compact audit details.
module AdminHelper
  # The admin tab a controller's pages belong to (layouts/admin).
  def admin_tab
    return :euro if controller_path.start_with?("admin/euro/")

    { "dashboard" => :overview, "audit_events" => :audit }.fetch(controller_name) { controller_name.to_sym }
  end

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

  # Phones show the main columns of an admin table; the "+" at the end of a row opens the row below it with the
  # rest (row-expander), as the standings do.
  def admin_more(detail_id)
    tag.td(class: "w-px px-1 text-right sm:hidden") do
      tag.button(type: "button", title: t("profiles.details"), "aria-controls": detail_id, "aria-expanded": false,
                 data: { admin_more: true, action: "row-expander#toggle" },
                 class: "inline-flex size-[24px] items-center justify-center rounded-[5px] border border-line-strong " \
                        "font-display text-[13px] font-bold leading-none text-muted hover:text-ink " \
                        "aria-expanded:border-ink aria-expanded:bg-ink aria-expanded:text-ground") do
        tag.span("+", "aria-hidden": true, data: { sign: true }) + tag.span(t("profiles.details"), class: "sr-only")
      end
    end
  end

  # The row a "+" opens: columns = the columns a phone shows, the "+" included (a wider span adds empty columns).
  def admin_detail_row(detail_id, columns:, &block)
    tag.tr(id: detail_id, hidden: true, class: "sm:hidden", data: { admin_detail: true }) do
      tag.td(colspan: columns, class: "p-0") do
        tag.div(class: "flex flex-wrap items-end gap-x-6 gap-y-2.5 px-3.5 py-3", &block)
      end
    end
  end

  # One labelled value of that row.
  def admin_detail(label, &block)
    tag.div(class: "min-w-0 max-w-full") do
      tag.div(label, class: "text-[10.5px] font-semibold uppercase tracking-[0.06em] text-muted") +
        tag.div(class: "mt-0.5 break-words text-[13px] text-ink", &block)
    end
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

  # "Ana, Rui and 2 more": who waits in a row of the Overview's board, the rest counted.
  def admin_waiting_names(row)
    more = row.number - row.names.size
    names = row.names.join(", ")
    more.positive? ? t("admin.overview.waiting.and_more", names: names, count: more) : names
  end

  # How long the oldest one of a row has waited: "waiting since today", "waiting for 4 days".
  def admin_waiting_since(time)
    days = ((Time.current - time) / 1.day).floor
    days.zero? ? t("admin.overview.waiting.since_today") : t("admin.overview.waiting.since", count: days)
  end
end
