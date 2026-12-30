# frozen_string_literal: true

# The public event pages (/t/:slug, /pairings, /standings, /me): state chip and the event header card.
module EventsHelper
  include EventZoneHelper

  # The cut round being played ("Top 16", "Finals"); "Top <cut size>" before its first round exists.
  def cut_state_label(event, round_number)
    name = event.single_elimination_round_name(round_number) if round_number.to_i > event.number_of_swiss_rounds
    name || t("play.events.state.single_elimination", size: event.top_cut_size)
  end

  def event_state_label(event, round_number)
    return event_opens_label(event) if event.registration_open? && event.registration_waiting?
    return t("play.events.state.registration_closed") if event.registration_over?

    case event.state
    when "swiss" then t("play.events.state.swiss", number: round_number || 1)
    when "single_elimination" then cut_state_label(event, round_number)
    else t("play.events.state.#{event.state}")
    end
  end

  # "Opens 20 Mar, 18:00": registration open with its opening time still to come (2026-12-17).
  def event_opens_label(event)
    t("play.events.state.opens", at: event_time(event, event.registration_opens_at, "%-d %b, %H:%M"))
  end

  # "cEDH", "Bracket 3" or "Legacy · Bo3".
  def event_format_label(event)
    return play_label(event.play) unless event.one_v_one?

    t("play.events.format_badge", game_format: play_label(event.play), games: event.match_games)
  end

  # "cEDH", "Bracket 3", "Legacy": one of Event::PLAYS.
  def play_label(play)
    t("play.formats.#{play}")
  end

  # The options of a Format filter (all: the words of the blank one): under Commander and 1v1 when there are both.
  def play_options(plays, selected, all: nil)
    blank = all ? [[all, ""]] : []
    pods, duels = plays.partition { |play| play.in?(Event::POD_PLAYS) }.map { |kind| kind.map { |play| [play_label(play), play] } }
    return options_for_select(blank + pods + duels, selected) if pods.empty? || duels.empty?

    options_for_select(blank, selected) + grouped_options_for_select(format_kinds(pods, duels), selected)
  end

  # [["Commander", pods], ["1v1", duels]]
  def format_kinds(pods, duels)
    Event::FORMATS.map { |format| t("organizer.format_options.#{format}") }.zip([pods, duels])
  end

  # Header eyebrow: "Swiss round 3 · cEDH · pods of four · live" (live only while a round is running); "Sold out"
  # in place of "Registration open" once the enrolled players fill the maximum.
  def play_state_line(event, round, players = nil)
    parts = [header_state(event, round, players)]
    parts << t("play.header.live") if round&.started? && round.finished_at.nil?
    parts.join(" · ")
  end

  def header_state(event, round, players)
    at = ticket_check_in_at(event)
    return t("play.events.state.sold_out") if at.nil? && header_sold_out?(event, players)

    state = at ? ticket_check_in_text(event, at) : event_state_label(event, round&.number)
    # The line under the name already gives the zone (play_info_line).
    event_header_zone(event) ? state.delete_suffix(event_zone_note(event).to_s) : state
  end

  # Registration open (also while it waits for its opening time: a full event reads Sold out) and
  # the enrolled players fill the maximum. Only that state: a full open-tables league in play keeps its own word.
  def header_sold_out?(event, players)
    return false if players.nil? || !event.registration_open? || event.registration_over?

    event.sold_out?(players)
  end

  # The line over Register on a tournament's and a league's page, in the tickets' words: "24/32 registered · 10,00 €"
  # (2026-12-24). Who waits only when somebody does, the price only while one can register.
  def registration_line(event, enrolled, waitlist: 0, price: false)
    count = tag.b(ticket_count(event, enrolled, word: true), class: "text-ink [&_em]:not-italic")
    safe_join([count, (t("play.events.counts_waitlist", count: waitlist) if waitlist.positive?),
               (tournament_price(event) if price)].compact, " · ")
  end

  # The event's start in the given format, or "Date to be announced" while the organizer keeps it unannounced.
  # With an hour in it, the event's zone too when it is not the site's.
  def event_date(event, format)
    return t("play.events.date_tba") if event.date_tba

    format.to_s.include?("%H") ? event_time(event, event.start_time, format) : l(event.start_time, format: format)
  end

  # Header line: "4 Nov 2026 · Lisboa · 16 players" (the city is the last part of the address), then the zone of every
  # hour on the page when it is not the site's.
  def play_info_line(event, players)
    city = event.online? ? t("leagues.online.place") : event.address.to_s.split(",").last.to_s.strip.presence
    [(event_date(event, "%-d %b %Y") if event.start_time), city, t("play.header.players", count: players),
     event_header_zone(event)].compact.join(" · ")
  end

  def event_header_zone(event) = (event_zone_words(event) unless event.site_zone? || event.date_tba)

  # About card format line: "cEDH · pods of four · 4 Swiss rounds · Swiss pods · Byes · Top 4 · 80 min rounds".
  def play_format_line(event)
    swiss, cut = tournament_structure(event).values_at(:swiss, :cut).map(&:to_i)
    [event_format_label(event), (t("organizer.shell.swiss_rounds", count: swiss) if swiss.positive?),
     pairing_mode_name(event), (uneven_field_name(event) if event.byes?),
     cut.positive? ? t("organizer.top_cut_option", size: cut) : t("organizer.no_cut"),
     t("play.header.round_minutes", minutes: event.round_minutes)].compact.join(" · ")
  end
end
