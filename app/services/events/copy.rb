# frozen_string_literal: true

module Events
  # "Copy event" (2026-12-22): a new event form filled in from one of the organizer's own, for a store that runs
  # the same event every week. Only settings are copied, never players, rounds, staff or results, nor what belongs to
  # that one event: its state, link, Euro tickets, the request to be featured, a date to be announced.
  module Copy
    extend self

    LEAGUE = %i[
      name description prizes address country time_zone schedule rules price currency wager_percentage play_mode
      starting_points draw_rule top_cut_size min_games_for_cut max_games_per_week max_games_vs_same_opponent
      round_minutes result_confirmation live_counter_enabled pods_of_three judge_center_enabled registration_mode
      online discord_invite_url unlisted player_names circuit_id show_penalty_history game_format
      accepting_judges judges_wanted judges_offer proxy_friendly proxies proxy_policy
    ].freeze
    TOURNAMENT = (Tournament::SETTINGS_ATTRIBUTES - %i[
      state slug cover start_time end_time registration_opens_at date_tba featured_requested road_ticket_count
      minimum_participants maximum_participants
    ]).freeze
    # Fixed by the site when the swiss starts, so they may be that day's suggestion and not a choice: the copy goes
    # back to the suggestion.
    FROZEN_AT_START = %i[swiss_rounds_count top_cut_size].freeze
    # What only makes sense in a 1v1 event: left behind while 1v1 is paused, when the copy can only be pods.
    ONE_V_ONE = (%i[format game_format match_games] + FROZEN_AT_START + Event::POINT_ATTRIBUTES.map(&:to_sym)).freeze

    def build(source)
      names = source.is_a?(League) ? LEAGUE : TOURNAMENT
      names -= FROZEN_AT_START if source.is_a?(Tournament) && source.rounds.exists?
      names -= ONE_V_ONE if source.one_v_one? && !Features.on?(:one_v_one)
      source.class.new(names.index_with { |name| source.public_send(name) }
        .merge(participants_range: source.participants_range, **dates(source)))
    end

    # The same picture (the file is shared, not stored twice), unless the form brought another one.
    def cover(source, event)
      event.cover.attach(source.cover.blob) if source&.cover&.attached? && !event.cover.attached?
    end

    private

    # The same weekday and hour, moved on by whole weeks to the first one still to come.
    def dates(source)
      weeks = 1
      weeks += 1 while source.start_time.advance(weeks: weeks).past?
      opens_at = source.registration_opens_at&.advance(weeks: weeks)
      { start_time: source.start_time.advance(weeks: weeks), end_time: source.end_time.advance(weeks: weeks),
        registration_opens_at: (opens_at if opens_at&.future?) }
    end
  end
end
