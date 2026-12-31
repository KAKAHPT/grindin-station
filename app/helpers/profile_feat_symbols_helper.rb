# frozen_string_literal: true

# The symbols before a player's feats (Profiles::Feats) and before the lines of a judge's record (judge_facts): fine
# lines on a 24 px grid in currentColor, as the judge's figures. The size and the grey are in .pp-feats.
module ProfileFeatSymbolsHelper
  PEOPLE = "M15 8a3 3 0 1 1-6 0 3 3 0 0 1 6 0zM6 19c0-3.5 2.5-6 6-6s6 2.5 6 6M5.8 6.2a2.3 2.3 0 0 0 0 4.3" \
           "M18.2 6.2a2.3 2.3 0 0 1 0 4.3M2.5 17c0-1.9.8-3.2 2.2-4M21.5 17c0-1.9-.8-3.2-2.2-4"

  PROFILE_FEAT_SYMBOLS = {
    # A player's feats: a bracket, a calendar, a table won, a chair, the field, a shield, a rising line.
    cut_streak: "M4 5h5.5v14H4M9.5 12H20M16.5 8.5 20 12l-3.5 3.5",
    month_streak: "M6 5h12a2 2 0 0 1 2 2v11a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2zM8 3v4M16 3v4M4 10h16" \
                  "M8.5 15l2.5 2.3 4.5-4.3",
    table_streak: "M9 7h6a2 2 0 0 1 2 2v6a2 2 0 0 1-2 2H9a2 2 0 0 1-2-2V9a2 2 0 0 1 2-2zM10 3.5h4M10 20.5h4" \
                  "M3.5 10v4M20.5 10v4M9.8 12.1l1.6 1.5 2.9-3",
    seat_four_wins: "M7 3v18M7 13h10v8M7 5.5h1.5a2 2 0 0 1 2 2V13",
    big_cut: PEOPLE,
    clean_swiss: "M12 3l7.5 2.6v5.6c0 4.5-3 7.9-7.5 9.8-4.5-1.9-7.5-5.3-7.5-9.8V5.6zM8.7 12l2.4 2.3 4.3-4.5",
    peak_elo: "M3.5 17.5l5.7-6 3.6 3.6 7.2-8M15 7h5.2v5.2",
    # A judge's record: verified, an hourglass, swords, three cards, a shop, the field, a pencil, a stopwatch.
    verified: "M20.5 12a8.5 8.5 0 1 1-17 0 8.5 8.5 0 0 1 17 0zM8.3 12.2l2.6 2.5 4.9-5.1",
    since: "M6 3h12M6 21h12M7.5 3c0 5 4.5 6 4.5 9s-4.5 4-4.5 9M16.5 3c0 5-4.5 6-4.5 9s4.5 4 4.5 9",
    tournaments: "M4 4l10.5 10.5M12.5 16.5l4-4M15 15l4.5 4.5M20 4 9.5 14.5M7.5 12.5l4 4M9 15l-4.5 4.5",
    leagues: "M9.4 5.5h5.2a1.4 1.4 0 0 1 1.4 1.4v9.2a1.4 1.4 0 0 1-1.4 1.4H9.4A1.4 1.4 0 0 1 8 16.1V6.9" \
             "a1.4 1.4 0 0 1 1.4-1.4zM8 6 4.7 7.1a1.4 1.4 0 0 0-.9 1.7l2.9 8.8a1.4 1.4 0 0 0 1.7.9l3-1" \
             "M16 6l3.3 1.1a1.4 1.4 0 0 1 .9 1.7l-2.9 8.8a1.4 1.4 0 0 1-1.7.9l-3-1",
    organizers: "M4 9.5V20h16V9.5M3 9.5 5 4h14l2 5.5M3 9.5a3 3 0 0 0 6 0 3 3 0 0 0 6 0 3 3 0 0 0 6 0M9.5 20v-5h5v5",
    largest: PEOPLE,
    corrected: "M4.5 19.5l.9-4L15.6 5.3a2.2 2.2 0 0 1 3.1 3.1L8.5 18.6zM13.5 7.4l3.1 3.1",
    rounds_closed: "M19 13.5a7 7 0 1 1-14 0 7 7 0 0 1 14 0zM12 9.8v3.7l2.4 1.7M9.8 3h4.4M12 3v3.5"
  }.freeze

  def profile_feat_symbol(key)
    tag.svg(tag.path(d: PROFILE_FEAT_SYMBOLS.fetch(key)), viewBox: "0 0 24 24", fill: "none", stroke: "currentColor",
                                                          "stroke-width": "1.7", "stroke-linecap": "round",
                                                          "stroke-linejoin": "round", "aria-hidden": "true")
  end
end
