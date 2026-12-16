# frozen_string_literal: true

module ProfileMarksHelper
  STAR = "l1.5 3 3.3.5-2.4 2.3.6 3.3-3-1.6-3 1.6.6-3.3-2.4-2.3 3.3-.5z"
  RIBBON = "M15 3h7l5 14M33 3h-7l-5 14"
  FILL = { fill: "currentColor", "fill-opacity": "0.17" }.freeze
  # Fine-line drawings (48x48) of the achievements, lightly filled: a trophy for a win, a medal with laurels and a
  # star for 2nd to 4th, and a plain medal for another top cut. Shared by the profile band and the event rows.
  PROFILE_ACHIEVEMENT_SHAPES = {
    win: [
      [:path, { d: "M14 9H9.5c-1 6 1.3 11 6.8 13.2M34 9h4.5c1 6-1.3 11-6.8 13.2" }],
      [:path, { d: "M14 5.5h20V15c0 7.4-4.3 12.6-10 13.2C18.3 27.6 14 22.4 14 15z", **FILL }],
      [:path, { d: "M24 10.4#{STAR}", fill: "currentColor", "stroke-width": "1" }],
      [:path, { d: "M22 28.2v5h4v-5M18.5 33.2h11M16 36.5h16l1.6 5.5H14.4zM12.5 44.5h23" }]
    ],
    top4: [
      [:path, { d: RIBBON }],
      [:path, { d: "M18.5 3l5 14M29.5 3l-5 14", "stroke-width": "1", "stroke-opacity": "0.7" }],
      [:circle, { cx: 24, cy: 31, r: 12.5, **FILL }],
      [:circle, { cx: 24, cy: 31, r: 9, "stroke-width": "1.2", "stroke-opacity": "0.8" }],
      [:path, { d: "M17.2 35.5c-1.6-2.8-1.4-6.4.6-9M30.8 35.5c1.6-2.8 1.4-6.4-.6-9", "stroke-width": "1.2" }],
      [:path, { d: "M24 26#{STAR}", fill: "currentColor", "stroke-width": "1" }]
    ],
    cut: [
      [:path, { d: RIBBON }],
      [:circle, { cx: 24, cy: 31, r: 11, **FILL }],
      [:circle, { cx: 24, cy: 31, r: 7.6, "stroke-width": "1.2", "stroke-opacity": "0.8" }]
    ]
  }.freeze

  # The feats' line drawings (24x24, Profiles::Feats::KINDS), drawn in the sticker's metal (owner, 2026-12-16).
  PROFILE_FEAT_SHAPES = {
    flame: [[:path,
             { d: "M12 3c1 3.5 5 5.5 5 10a5 5 0 0 1-10 0c0-2 1-3.5 2-4.5.3 1.6 1.2 2.5 2 2.5-.6-2.8.2-5.6 1-8z" }]],
    cal: [[:rect, { x: 4, y: 5, width: 16, height: 15, rx: 3 }], [:path, { d: "M8 3v4M16 3v4M4 10h16" }],
          [:path, { d: "M8.5 14.5l2 2 4-4" }]],
    trophy: [[:path, { d: "M7 4h10v5a5 5 0 0 1-10 0z" }],
             [:path, { d: "M7 6H4.5c0 3 1.5 4.5 3 5M17 6h2.5c0 3-1.5 4.5-3 5M12 14v3M8.5 20h7M9.5 17h5" }]],
    bolt: [[:path, { d: "M13 3L5 14h6l-1 7 8-11h-6z" }]],
    seat: [[:rect, { x: 4, y: 4, width: 7, height: 7, rx: 1.5 }],
           [:rect, { x: 13, y: 4, width: 7, height: 7, rx: 1.5 }],
           [:rect, { x: 4, y: 13, width: 7, height: 7, rx: 1.5 }],
           [:rect, { x: 13, y: 13, width: 7, height: 7, rx: 1.5, fill: "currentColor", "fill-opacity": "0.35" }]],
    crowd: [[:circle, { cx: 8, cy: 8, r: 3 }], [:circle, { cx: 16.5, cy: 9, r: 2.5 }],
            [:path, { d: "M3 19c.5-3.5 2.6-5 5-5s4.5 1.5 5 5M13.5 19c.4-2.6 1.6-4 3-4s2.8 1.2 3.5 4" }]],
    shield: [[:path, { d: "M12 3l7 3v6c0 4.5-3 7.5-7 9-4-1.5-7-4.5-7-9V6z" }], [:path, { d: "M9 12l2 2 4-4" }]],
    up: [[:path, { d: "M4 17l6-6 4 4 6-7" }], [:path, { d: "M15 8h5v5" }]],
    cards: [[:rect, { x: 7, y: 4, width: 11, height: 15, rx: 2, transform: "rotate(8 12 12)" }],
            [:rect, { x: 5, y: 5, width: 11, height: 15, rx: 2, transform: "rotate(-6 10 12)" }]],
    flag: [[:path, { d: "M5 21V4M5 4h11l-2 4 2 4H5" }]]
  }.freeze

  def profile_feat_icon(name)
    shapes = PROFILE_FEAT_SHAPES.fetch(name.to_sym).map { |shape, attrs| tag.public_send(shape, **attrs) }
    tag.svg(viewBox: "0 0 24 24", fill: "none", stroke: "currentColor", "stroke-width": "1.8",
            "stroke-linecap": "round", "stroke-linejoin": "round", class: "pf-feat-ic", "aria-hidden": "true") do
      safe_join(shapes)
    end
  end

  # The drawing of an achievement, with its name as the tooltip.
  def profile_achievement_icon(kind, css, title: nil, data: {})
    shapes = PROFILE_ACHIEVEMENT_SHAPES.fetch(kind).map { |name, attrs| tag.public_send(name, **attrs) }
    tag.svg(viewBox: "0 0 48 48", fill: "none", stroke: "currentColor", "stroke-width": "2",
            "stroke-linecap": "round", "stroke-linejoin": "round", class: css, data: data,
            role: (title ? "img" : nil), "aria-hidden": (title ? nil : "true")) do
      safe_join([(tag.title(title) if title), *shapes].compact)
    end
  end
end
