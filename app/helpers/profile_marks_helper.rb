# frozen_string_literal: true

module ProfileMarksHelper
  # Filled drawings (24x24) of the profile's marks: a cup for the wins, a medal on its ribbon for the finals and a
  # rosette for the top cuts.
  PROFILE_MARKS = {
    wins: ["M6.4 3h11.2v1.6h3.2v2.7c0 2.7-1.7 4.6-4.2 5-.8 1.3-2 2.2-3.5 2.6v2.6h2.5a1 1 0 0 1 1 1V21H7.4" \
           "v-2.5a1 1 0 0 1 1-1h2.5v-2.6c-1.5-.4-2.7-1.3-3.5-2.6-2.5-.4-4.2-2.3-4.2-5V4.6h3.2z" \
           "m0 3.4H5v.9c0 1.4.6 2.4 1.7 2.9a9 9 0 0 1-.3-2.2zm11.2 0V8a9 9 0 0 1-.3 2.2c1.1-.5 1.7-1.5 1.7-2.9v-.9z"],
    finals: ["M4.6 2.5h4.9L12 7.2l2.5-4.7h4.9l-4 7.2a6.6 6.6 0 1 1-6.8 0z" \
             "M12 11.6l-1.15 2.33-2.57.37 1.86 1.8-.44 2.56L12 17.45l2.3 1.21-.44-2.56 1.86-1.8-2.57-.37z"],
    cuts: ["M12 1.8l1.9 1.4 2.35-.2.95 2.15 2.15.95-.2 2.35L20.6 10.4l-1.45 1.9.2 2.35-2.15.95-.95 2.15-2.35-.2" \
           "L12 19l-1.9-1.45-2.35.2-.95-2.15-2.15-.95.2-2.35L3.4 10.4l1.45-1.95-.2-2.35L6.8 5.15 7.75 3l2.35.2z" \
           "M12 6.9a3.5 3.5 0 1 0 0 7 3.5 3.5 0 0 0 0-7z",
           "M7.6 19.1l2.3-.2.9.7-1.2 3.2-1.6-1.5-2.1.5zM16.4 19.1l-2.3-.2-.9.7 1.2 3.2 1.6-1.5 2.1.5z"]
  }.freeze

  def profile_mark_icon(key)
    shapes = PROFILE_MARKS.fetch(key).map { |path| tag.path(d: path, "fill-rule": "evenodd") }
    tag.svg(safe_join(shapes), viewBox: "0 0 24 24", fill: "currentColor", "aria-hidden": "true")
  end
end
