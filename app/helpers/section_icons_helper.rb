# frozen_string_literal: true

# Small drawn symbols before the section titles of /events (owner, 2026-12-05): Featured a star, the next events an
# hourglass, Tournaments crossed swords, Leagues a fan of three cards, the visitor's running events a flame. Each is
# drawn in its own colour, without a square since 2026-12-15 (.sec-ic-<kind> in application.css). Drawn for Grindin,
# 24 px grid, strokes.
module SectionIconsHelper
  FAN_CARD = { x: 8, y: 3.5, width: 8, height: 12, rx: 1.4 }.freeze
  SOLID = { fill: "currentColor", stroke: "none" }.freeze

  SECTION_ICONS = {
    featured: [[:path,
                { d: "M12 3.2l2.6 5.7 6.2.6-4.7 4.2 1.4 6.1L12 16.6l-5.5 3.2 1.4-6.1-4.7-4.2 6.2-.6z", **SOLID }]],
    next_up: [[:path, { d: "M6 3h12M6 21h12M7.5 3c0 5 4.5 6 4.5 9s-4.5 4-4.5 9M16.5 3c0 5-4.5 6-4.5 9s4.5 4 4.5 9" }],
              [:path, { d: "M9.3 19.6h5.4L12 16.8z", **SOLID }]],
    tournaments: [[:path,
                   { d: "M4 4l10.5 10.5M12.5 16.5l4-4M15 15l4.5 4.5M20 4 9.5 14.5M7.5 12.5l4 4M9 15l-4.5 4.5" }]],
    leagues: [[:rect, { **FAN_CARD, transform: "rotate(-18 12 19)" }],
              [:rect, { **FAN_CARD, transform: "rotate(18 12 19)" }],
              [:rect, FAN_CARD]],
    # Circuits: three stops joined into one road (owner, 2026-12-08: circuits on /events).
    circuits: [[:circle, { cx: 5.5, cy: 17.5, r: 2.3 }], [:circle, { cx: 12, cy: 6.5, r: 2.3 }],
               [:circle, { cx: 18.5, cy: 17.5, r: 2.3 }],
               [:path, { d: "M6.7 15.5 10.8 8.5M13.2 8.5l4.1 7M7.8 17.5h8.4" }]],
    ongoing: [[:path, { d: "M12 2.8c.8 3.6 5.8 5.7 5.8 11a5.8 5.8 0 0 1-11.6 0c0-2.8 1.7-4 2-5.8 1.2.9 2 2.1 2.1 " \
                           "3.3.3-3 .9-6.1 1.7-8.5z" }]]
  }.freeze

  def section_icon(kind, small: false)
    shapes = safe_join(SECTION_ICONS.fetch(kind).map { |name, attributes| tag.public_send(name, **attributes) })
    svg = tag.svg(shapes, viewBox: "0 0 24 24", fill: "none", stroke: "currentColor", "stroke-width": 1.7,
                          "stroke-linecap": "round", "stroke-linejoin": "round")
    tag.span(svg, class: ["sec-ic", "sec-ic-#{kind}", ("sec-ic-sm" if small)], data: { section_icon: kind },
                  "aria-hidden": "true")
  end
end
