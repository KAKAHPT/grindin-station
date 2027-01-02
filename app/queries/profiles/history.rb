# frozen_string_literal: true

module Profiles
  # A player's finished events, newest first, for the public profile; of_players answers for several players at once (a
  # team's page). A fixed number of queries whatever the number of events or players: participations joined to their
  # events, circuits and organizers, results, field sizes, swiss seats, cut participations and (for tournaments without
  # a set cut) enrolled counts.
  # `swiss_games` is each swiss round's [seat, result] in round order (seat nil in 1v1, result :win, :loss, :draw or
  # :bye; nil for a league), for the profile's feats.
  class History # rubocop:disable Metrics/ClassLength -- one method per figure of a row
    Row =
      Data.define(:event, :position, :participants, :wins, :losses, :draws, :decklist_visible, :decklist,
                  :games, :made_cut, :cut_size, :commander, :organizer_name, :format_line, :season, :round_seats,
                  :kind, :swiss_games) do
        # A cut that reached the last table: first to fourth in tables of four, the last two in 1v1.
        def final? = made_cut && position.present? && position <= (event.try(:one_v_one?) ? 2 : 4)

        # The one mark of an event, the best thing done in it: won it, else reached its last table, else its cut.
        def mark
          return :wins if position == 1

          final? ? :finals : (:cuts if made_cut)
        end

        # The same for "Kraum / Tymna" and "Tymna / Kraum".
        def pair = commander.to_s.split(%r{\s*/+\s*}).sort.join(" / ")
      end
    SWISS_OUTCOMES = { "Win" => :win, "Draw" => :draw, "Advance" => :bye }.freeze

    # events: what counts for the others (Event.shown); the player's own My events passes every event.
    def self.call(user:, events: Event.shown)
      user.player ? new(user.player.event_participations, events).call.values.flatten : []
    end

    # { player id => [Row] }, newest first, with an empty list for who played none.
    def self.of_players(player_ids, events: Event.shown)
      entries = EventParticipant.where(player_id: player_ids).preload(player: :user)
      player_ids.index_with { [] }.merge(new(entries, events).call)
    end

    def initialize(entries, events)
      @entries = entries
      @events = events
    end

    # { player id => [Row] } of whoever played any.
    def call
      participations = finished_participations
      return {} if participations.empty?

      context = { sizes: field_sizes(participations), seats: seats_by_round(participations),
                  cut_ids: cut_ids(participations), cut_sizes: cut_sizes(participations) }
      participations.group_by(&:player_id).transform_values do |entries|
        entries.map { |participation| row(participation, context) }
      end
    end

    private

    # The events they played: never one they only waited for, nor one they did not show up to.
    def finished_participations
      @entries.where(events: { state: Tournament.states[:finished] }).merge(@events)
        .eager_load(event: [:circuit, { event_organizer: :user }]).preload(results: :round)
        .order("events.start_time DESC").select { |entry| entry.counted? || entry.ranked? }
    end

    def field_sizes(participations) = EventParticipant.counts(participations.map(&:event_id))

    # { participant id => { swiss round number => seat } } over the finished or published swiss rounds. Multiplayer
    # events only: 1v1 seats are random and never shown.
    def seats_by_round(participations)
      ids = participations.reject { |participation| participation.event.one_v_one? }.map(&:id)
      Seating.joins(pod: :round).where(event_participant_id: ids, rounds: { type: "SwissRound" })
        .where("rounds.finished_at IS NOT NULL OR rounds.published = TRUE")
        .pluck(:event_participant_id, "rounds.number", :order)
        .group_by(&:first).transform_values { |seats| seats.to_h { |_, number, seat| [number, seat] } }
    end

    # [[seat, :win | :loss | :draw | :bye], ...] over the closed swiss rounds, in round order (a penalty is a loss).
    def swiss_games(participation, by_round)
      return if participation.event.is_a?(League)

      swiss_results(participation).map { |res| [by_round[res.round.number], SWISS_OUTCOMES.fetch(res.type, :loss)] }
    end

    def swiss_results(participation)
      participation.results.select { |result| result.round.is_a?(SwissRound) }.sort_by { |result| result.round.number }
    end

    # Participants seated in a cut pod (a tournament's single elimination or a league's top cut), or advanced
    # through a cut round without one (a bye).
    def cut_ids(participations)
      cut = { rounds: { type: %w[SingleEliminationRound LeagueCutRound] } }
      seated = Seating.joins(pod: :round).where(cut).select(:event_participant_id)
      advanced = Advance.current.joins(:round).where(cut).select(:event_participant_id)
      EventParticipant.where(id: participations.map(&:id))
        .where(id: seated).or(EventParticipant.where(id: advanced)).pluck(:id).to_set
    end

    # { event id => cut size } for tournaments, as Tournament#top_cut_size_or_suggested: a cut left unset is
    # the suggestion for the enrolled players, counted for all those events in one query. A league stores the cut
    # it made (League#top_cut_size).
    def cut_sizes(participations)
      events = participations.map(&:event)
      tournaments = events.grep(Tournament)
      enrolled = enrolled_counts(tournaments.select { |event| event.top_cut_size.nil? })
      tournaments.to_h { |event| [event.id, event.top_cut_size || suggested_cut(event, enrolled)] }
        .merge(events.grep(League).to_h { |event| [event.id, event.top_cut_size] })
    end

    def suggested_cut(event, enrolled)
      Tournaments::Structure.suggested(enrolled.fetch(event.id, 0), format: event.format)[:top_cut_size]
    end

    def enrolled_counts(events)
      events.empty? ? {} : EventParticipant.enrolled.where(event_id: events.map(&:id)).group(:event_id).count
    end

    # Same text as EventsHelper#event_format_label.
    def format_line(event)
      return I18n.t(event.cedh? ? "play.header.multiplayer" : "play.formats.#{event.play}") unless event.one_v_one?

      I18n.t("play.events.format_badge", game_format: I18n.t("play.formats.#{event.play}"),
                                         games: event.match_games)
    end

    def row(participation, context)
      event = participation.event
      Row.new(event: event, position: participation.final_position, participants: context[:sizes].fetch(event.id, 0),
              **record(participation), **decklist(participation), **cut(participation, context),
              **seat_fields(participation, context), **event_fields(event))
    end

    # Each swiss round's seat, nil for 1v1 (no seats shown), and the swiss games.
    def seat_fields(participation, context)
      by_round = context[:seats].fetch(participation.id, {})
      in_order = by_round.sort.map(&:last) unless participation.event.one_v_one?
      { round_seats: in_order, swiss_games: swiss_games(participation, by_round) }
    end

    def event_fields(event)
      { organizer_name: event.event_organizer.user&.name.to_s, format_line: format_line(event),
        season: event.circuit&.name, kind: event.is_a?(League) ? "league" : "tournament" }
    end

    def record(participation)
      wins = participation.number_of_wins
      losses = participation.number_of_losses
      draws = participation.number_of_draws
      { wins: wins, losses: losses, draws: draws, games: wins + losses + draws }
    end

    def decklist(participation)
      participation.event
      visible = participation.decklist_public?
      { decklist_visible: visible, decklist: (participation.decklist if visible),
        commander: participation.commander_text }
    end

    def cut(participation, context)
      { made_cut: context[:cut_ids].include?(participation.id),
        cut_size: context[:cut_sizes][participation.event_id]&.nonzero? }
    end
  end
end
