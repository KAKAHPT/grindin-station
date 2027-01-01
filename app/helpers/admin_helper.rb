# frozen_string_literal: true

# The /admin pages: the sparkline bars and the compact audit details (the menu: AdminMenuHelper).
module AdminHelper
  # The admin tab a controller's pages belong to (layouts/admin).
  def admin_tab
    return :euro if controller_path.start_with?("admin/euro/")

    { "dashboard" => :overview, "audit_events" => :audit, "event_control" => :events,
      "stream_kits" => :stream_kit, "api_keys" => :api }
      .fetch(controller_name) { controller_name.to_sym }
  end

  # Inline SVG bars of values (oldest first), 2 px apart, the largest the full height, a zero a 1 px stub on the
  # base line; no axes. The fill is the text colour (the Overview's cards, option A).
  def sparkline(values, width: 120, height: 28)
    tag.svg(class: "sparkline", viewBox: "0 0 #{width} #{height}", preserveAspectRatio: "none", "aria-hidden": true) do
      safe_join(sparkline_bars(values, width, height).map do |x, bar_width, bar_height|
        tag.rect(x: x, y: (height - bar_height).round(1), width: bar_width, height: bar_height, rx: 1,
                 fill: "currentColor")
      end)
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

  # "12 played, 3 in the last 3 months, 2 to come, 80 players": a format's figures on a phone (Admin::FormatFigures).
  def format_figures_line(row)
    figures = row.to_h.select { |_, number| number.positive? }
    return t("admin.formats.none") if figures.empty?

    figures.map { |figure, number| t("admin.formats.words.#{figure}", count: number) }.join(", ")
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

  # One labelled value of that row; row: true puts a switch at the end of its own line.
  def admin_detail(label, row: false, &block)
    if row
      return tag.div(class: "switch-row w-full") do
        tag.span(label, "aria-hidden": true) + tag.span(class: "flex", &block)
      end
    end

    tag.div(class: "min-w-0 max-w-full") do
      tag.div(label, class: "text-[12px] font-semibold text-muted") +
        tag.div(class: "mt-0.5 break-words text-[13px] text-ink", &block)
    end
  end

  # An audit action that records something going wrong (a failed sign-in, a rate limit) shows red, the rest is plain
  # grey words (2026-12-24).
  def audit_action_tone(action) = action.end_with?("failed", "limited") ? :danger : :muted

  # "key: value, key: value" from an audit row's data.
  def audit_details(data)
    data.to_h.map { |key, value| "#{key}: #{value}" }.join(", ")
  end

  # "Store · Tournaments per month: 3–5 · Players per tournament: 16–32": what a request to organize answered.
  def organizer_request_facts(request)
    facts = [(t("organizer_requests.answers.kinds.#{request.kind}") if request.kind.present?)]
    %w[events_per_month players_per_event].each do |field|
      value = request.public_send(field)
      next if value.blank?

      texts = "organizer_requests.answers.#{field}"
      facts << "#{t(texts)}: #{t("#{texts}_options.#{value}")}"
    end
    facts.compact.join(" · ")
  end

  SPARK_GAP = 2

  WELCOME_LANGUAGES = { "pt" => %w[PT BR AO MZ CV GW ST TL],
                        "es" => %w[ES MX AR CO CL PE VE EC GT CU BO DO HN PY SV NI CR PA UY PR GQ] }.freeze

  # The language an approved organizer is first written to in: their country's, English for any other.
  def welcome_language(account)
    WELCOME_LANGUAGES.find { |_, countries| countries.include?(account.country) }&.first || "en"
  end

  private

  # [x, width, height] of each bar.
  def sparkline_bars(values, width, height)
    bar_width = spark_bar_width(values.size, width)
    y_scale = height / [values.max.to_i, 1].max.to_f
    values.each_with_index.map do |value, index|
      [(index * (bar_width + SPARK_GAP)).round(1), bar_width, [value * y_scale, 1].max.round(1).to_f]
    end
  end

  def spark_bar_width(count, width) = ((width - (SPARK_GAP * (count - 1))) / [count, 1].max.to_f).round(1)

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
