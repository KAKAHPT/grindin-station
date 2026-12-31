# frozen_string_literal: true

# Turbo Stream names of the live pages ("my table" and the organizer round page). Broadcasts are
# rendered outside any request, so each stream carries the viewer's locale and is rendered once per
# locale: a page only ever receives copy in its own language.
module LiveBroadcasts
  extend self

  # One stream per participant: their table is rendered for them (seat, "You", what they may do).
  def table_stream(event, participant, locale = I18n.locale)
    [event, participant, locale.to_s]
  end

  # Staff on the round page, whatever their role: only role-free content goes here.
  def round_stream(round_id, locale = I18n.locale)
    "round:#{round_id}:#{locale}"
  end

  # Public pairings page (/t/:slug/pairings), whatever round it shows.
  def pairings_stream(event_id, locale = I18n.locale)
    "pairings:#{event_id}:#{locale}"
  end

  # My table and the Event page while the event runs: a round came out, started or closed (the banner's round and clock,
  # the player's place). Never a table's result, so a whole room does not reload at each one.
  def rounds_stream(event_id, locale = I18n.locale)
    "rounds:#{event_id}:#{locale}"
  end

  # Public standings page (/t/:slug/standings): changes when a round closes or a closed result is corrected.
  def standings_stream(event_id, locale = I18n.locale)
    "standings:#{event_id}:#{locale}"
  end

  # The event's Judge Center (staff only): its calls, who is on them and the tables' extra time.
  def judge_center_stream(event_id, locale = I18n.locale)
    "judge_center:#{event_id}:#{locale}"
  end

  # Morph-refreshes every open Judge Center of the event (debounced: a burst of changes is one refresh).
  def refresh_judge_center(event_id)
    each_locale do |locale|
      Turbo::StreamsChannel.broadcast_refresh_later_to(judge_center_stream(event_id, locale))
    end
  end

  # The Judge Center's own stream for notes and deck checks (2026-12-12): only the Judge Center pages listen, so a
  # note never reloads a league's other tabs, which listen to the calls' stream for the waiting-calls note.
  def judge_tools_stream(event_id, locale = I18n.locale)
    "judge_tools:#{event_id}:#{locale}"
  end

  # Morph-refreshes every open Judge Center of the event after a note or a deck check, the author's page too (no
  # request id): behind the sheet it shows the new mark at once; the sheet itself is in the permanent modal frame.
  # request_id: for a step whose answer draws the author's page.
  def refresh_judge_tools(event_id, request_id: nil)
    each_locale do |locale|
      Turbo::StreamsChannel.broadcast_refresh_later_to(judge_tools_stream(event_id, locale), request_id: request_id)
    end
  end

  def each_locale
    I18n.available_locales.each { |locale| I18n.with_locale(locale) { yield locale } }
  end

  # Morph-refreshes every round page open on the round (the page that made the change is skipped).
  def refresh_round(round_id, request_id: nil)
    each_locale do |locale|
      Turbo::StreamsChannel.broadcast_refresh_to(round_stream(round_id, locale), request_id: request_id)
    end
  end

  # Morph-refreshes every open public pairings page of the event. A table's change goes through
  # Live::RefreshPublicJob, so a burst of results sends visitors one refresh, not one per table.
  def refresh_pairings(event_id, request_id: nil)
    each_locale do |locale|
      Turbo::StreamsChannel.broadcast_refresh_later_to(pairings_stream(event_id, locale), request_id: request_id)
    end
  end

  # Morph-refreshes every open My table and Event page of the event.
  def refresh_rounds(event_id, request_id: nil)
    each_locale do |locale|
      Turbo::StreamsChannel.broadcast_refresh_later_to(rounds_stream(event_id, locale), request_id: request_id)
    end
  end

  # Morph-refreshes every open public standings page of the event (as the pairings).
  def refresh_standings(event_id, request_id: nil)
    each_locale do |locale|
      Turbo::StreamsChannel.broadcast_refresh_later_to(standings_stream(event_id, locale), request_id: request_id)
    end
  end

  # Replaces the participant's table (#my_table) with its current state.
  def broadcast_table(state)
    each_locale do |locale|
      Turbo::StreamsChannel.broadcast_replace_to(
        table_stream(state.event, state.participant, locale),
        target: "my_table", partial: "play/tables/table", locals: state.locals.merge(locale: locale)
      )
    end
  end
end
