# frozen_string_literal: true

# /my-events: the events the signed-in player is registered in first (running now as
# live cards with My table and Drop, then Upcoming · Past as rows or as the event tickets), then the events the
# user runs or works as staff as an agenda by month, with the way into the organizer's side.
class MyEventsController < ApplicationController
  include EventTickets

  LIMIT = 100
  FINISHED = Tournament.states.fetch("finished")

  # ?show=past swaps Upcoming for Past, ?show=saved for the events the player saved (saved events, 2026-12-09);
  # ?view=grid|list (remembered in a cookie, list by default) draws the
  # player's events as the event tickets or one row each; ?q= narrows them by name.
  def index
    events = my_events
    @running, rest = events.partition { |event| running?(event) || overdue?(event) }
    @past, @upcoming = rest.partition(&:finished?)
    @upcoming.reverse!
    @participants = my_registrations(events)
    load_saved(events)
    load_choices
    load_extras
    load_staffed
  end

  private

  # Beside the events: the league tables the player sits at, their table in each running tournament and their
  # results in past events.
  def load_extras # rubocop:disable Metrics/AbcSize
    @league_tables = my_league_tables if Features.on?(:leagues)
    entries = @running.grep(Tournament).filter_map { |event| @participants[event.id] }
    @tables = my_tables(entries)
    @knocked_out = EventParticipant.knocked_out_ids(entries.map(&:id)) # no My table for them
    @results = @past_tab ? Profiles::History.call(user: current_user, events: Event.all).index_by { |row| row.event.id } : {}
  end

  def load_staffed
    # Soonest first, the ones without an announced date last.
    @staffed = staffed_events.partition { |event, _| !event.date_tba }.flatten(1)
    @staff_enrolled = enrolled_counts(@staffed.map(&:first))
  end

  def load_choices
    @past_tab = params[:show] == "past"
    @saved_tab = params[:show] == "saved"
    @view = my_events_view
    @q = params[:q].to_s.squish
    return if @q.blank?

    @upcoming, @past, @saved = [@upcoming, @past, @saved].map { |list| list.select { |event| name_matches?(event) } }
  end

  def name_matches?(event)
    I18n.transliterate(event.name).downcase.include?(I18n.transliterate(@q).downcase)
  end

  # Like /events' Grid · List, but its own cookie and rows by default.
  def my_events_view
    view = params[:view]
    return cookies[:my_events_view].presence_in(VIEWS) || "list" unless VIEWS.include?(view)

    cookies[:my_events_view] = { value: view, expires: 1.year, httponly: true, same_site: :lax }
    view
  end

  # The events the user runs or works as staff (organizer, judge, scorekeeper, caster) and that are not
  # over, soonest first, each with their role: the way into the organizer's side of each.
  def staffed_events
    return [] unless current_user.staff?

    events = ticket_preload(staffed_scope).order(:start_time).limit(LIMIT).to_a
    roles = current_user.event_staff.where(event_id: events.map(&:id)).pluck(:event_id, :role).to_h
    events.map { |event| [event, roles.fetch(event.id, "organizer")] }
  end

  def staffed_scope
    over = Tournament.states.values_at("finished", "canceled")
    (Features.on?(:leagues) ? Event : Tournament).staffed_by(current_user).where.not(state: over)
  end

  # The league tables the player sits at right now (waiting for players, or full and not settled).
  def my_league_tables
    seats = LeagueTableSeat.active.where(event_participant_id: @participants.values.map(&:id))
    LeagueTable.where(id: seats.select(:league_table_id), state: %w[waiting filled])
      .preload(league: { cover_attachment: :blob }, participants: { player: :user }).to_a
  end

  # The viewer's table in each running tournament (latest published round, pod, seat) in two queries, whatever
  # the number of tournaments: Play::TableState.for would ask once per tournament.
  def my_tables(participants)
    return {} if participants.empty?

    rounds = latest_rounds(participants.map(&:event_id))
    pods = seated_pods(participants, rounds.values)
    participants.to_h do |entry|
      [entry.event_id, Play::TableState.new(participant: entry, round: rounds[entry.event_id], pod: pods[entry.id])]
    end
  end

  # Each participant's pod in those rounds, by participant id, with its seats.
  def seated_pods(participants, rounds)
    Seating.joins(:pod).where(event_participant_id: participants.map(&:id), pods: { round_id: rounds.map(&:id) })
      .preload(pod: :seatings).to_h { |seating| [seating.event_participant_id, seating.pod] }
  end

  def latest_rounds(event_ids)
    Round.published.where(event_id: event_ids).select("DISTINCT ON (rounds.event_id) rounds.*")
      .order(:event_id, number: :desc).index_by(&:event_id)
  end

  # The viewer's entry in each event, pointed at the event already loaded (the live cards read it).
  def my_registrations(events)
    by_id = events.index_by(&:id)
    EventParticipant.where(event_id: by_id.keys,
                           player: current_user.player).each_with_object({}) do |participant, entries|
      participant.association(:event).target = by_id[participant.event_id]
      entries[participant.event_id] = participant
    end
  end

  # How many events still to play the viewer is registered for, the Saved tab and the players counted on every event
  # of the page.
  # Also the events whose check-in is open and not done yet, soonest first, whatever the tab or the search: the
  # prompt at the top of the page (2026-12-13).
  def load_saved(events)
    @registered = (@running + @upcoming).count { |event| @participants[event.id]&.enrolled? }
    @saved = saved_events
    @enrolled = enrolled_counts(events + @saved)
    @check_ins = events.select { |event| @participants[event.id]&.check_in_waiting?(event) }.sort_by(&:start_time)
  end

  # The visible events the player saved and is not playing in (a dropped entry counts as not playing), not over,
  # soonest first.
  def saved_events
    scope = visible_events.where(id: current_user.saved_events.select(:event_id)).where.not(id: playing_in)
    ticket_preload(scope.not_over).order(:start_time)
      .limit(LIMIT).to_a
  end

  def playing_in = @participants.select { |_, participant| participant.playing? }.keys

  def my_events
    ticket_preload(visible_events.for_player(current_user.player)).order(start_time: :desc).limit(LIMIT).to_a
  end

  def running?(event) = event.is_a?(League) ? event.playing? : event.ongoing?

  # Past its end date but never finished (a league not yet played went to Past): it sits on top
  # with the events running now, since only a finished event is past.
  def overdue?(event) = !event.finished? && !event.date_tba && event.end_time.past?
end
