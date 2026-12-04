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
