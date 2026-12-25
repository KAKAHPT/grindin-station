# frozen_string_literal: true

module StreamKit
  # A tournament as plain data for the stream: only what a visitor without an account may see, plus the commanders the
  # players filled in (the kit's settings say if they show). Never a decklist, an e-mail, a note, or pairings not yet
  # published. A profile that is not public gives its name, its country and its commander, and nothing else (owner,
  # 2026-12-24): no picture, no place, no points, no record. A guest has no profile: the event's own figures show.
  #
  # {name, slug, city, players, over, finished, hidden (standings), swiss_rounds, cut_size, next_event, started,
  #  rounds: [{id, number, kind ("swiss" or "cut"), size (of a cut round), final, started_at, minutes, finished,
  #            byes: [id],
  #            tables: [{number, status, extra, seats: [id], results: {id => word}, winner, draw, ended}]}],
  #  cut: [{number, size, final, tables (how many)}], seeds: {id => place after the swiss},
  #  people: {id => {name, country, photo, commander, colors, account, private, rank, points, won, lost, drawn, rate,
  #                  gone}},
  #  order: [id, …] in the order of the standings}
  # A round has no name here: the overlay and the dock write it, each in its own language. Times are milliseconds.
  # With the standings hidden, rank, points, the record and the order stay empty.
  class Facts # rubocop:disable Metrics/ClassLength -- one short method per fact
    VERSION = 3
    KEPT = 1.minute
    COLOURS = %w[W U B R G].freeze
    STATUS = { completed: "completed", disputed: "disputed", review: "reported", pending: "reported" }.freeze

    # Read again after the stamp is taken, or a setting changed in between (hidden standings) would be kept as it was.
    def self.for(event)
      Rails.cache.fetch(["stream_kit/facts", VERSION, event.id, *stamp(event)], expires_in: KEPT) do
        new(event.class.find(event.id)).to_h
      end
    end

    # Changes with anything shown: the feeds' own mark, and what leaves no date behind: a round undone, a player
    # removed, the final places, a Discord name.
    def self.stamp(event) # rubocop:disable Metrics/AbcSize
      rounds = Round.where(event_id: event.id)
      [event.state, Feeds.last_change(event).utc.iso8601(6), rounds.count, rounds.published.maximum(:number),
       StreamKit.digest(EventParticipant.where(event_id: event.id).order(:id).pluck(:id, :final_position)),
       private_profiles(event), (discord_names(event) unless event.player_names == "name")]
    end

    # A profile closed while its player is on stream leaves it with the next answer, not a minute later.
    def self.private_profiles(event)
      people = Player.where(id: EventParticipant.where(event_id: event.id).select(:player_id)).select(:user_id)
      StreamKit.digest(User.where(id: people).where.not(visibility: "public").order(:id).pluck(:id))
    end

    def self.discord_names(event)
      people = Player.where(id: EventParticipant.where(event_id: event.id).select(:player_id)).select(:user_id)
      StreamKit.digest(Identity.where(provider: "discord", user_id: people).order(:id).pluck(:id, :name))
    end

    def initialize(event)
      @event = event
    end

    def to_h # rubocop:disable Metrics/AbcSize
      { name: @event.name, slug: @event.slug, city: city, players: @event.players_count, over: @event.over?,
        finished: @event.finished?,
        started: @event.points_locked?, hidden: hidden?, swiss_rounds: @event.number_of_swiss_rounds,
        cut_size: cut_size, next_event: next_event, rounds: rounds.map { |round| round_facts(round) },
        cut: cut_stages, seeds: seeds, people: people, order: order }
    end

    private

    def hidden? = @event.standings_hidden?

    def city = @event.address.to_s.split(",").last.to_s.strip.presence

    def cut_size = @event.rounds_info.dig(:top, :players).to_i

    # The organizer's next one, for the last screen: the day it is there, in its own time zone.
    def next_event # rubocop:disable Metrics/AbcSize
      scope = @event.event_organizer&.hidden_by_admin? ? Tournament.where(unlisted: false) : Tournament.listed
      coming = scope.visible.where(event_organizer_id: @event.event_organizer_id, date_tba: false)
        .where.not(id: @event.id).where(start_time: Time.current..).order(:start_time).first
      coming && coming.start_time.to_date.iso8601
    end

    def rounds
      @rounds ||= @event.rounds.published.order(:number)
        .preload(:results, pods: :seatings).each { |round| round.association(:event).target = @event }.to_a
    end

    def round_facts(round) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
      tables = round.pods.sort_by(&:number).select { |pod| pod.seatings.any? }.map { |pod| table_facts(round, pod) }
      seated = tables.flat_map { |table| table[:seats] }
      byes = round.results.grep(Advance).map(&:event_participant_id) - seated
      { id: round.id, number: round.number, kind: round.is_a?(SwissRound) ? "swiss" : "cut",
        size: cut_stage(round.number)&.dig(:size), final: round.duration.nil?,
        started_at: StreamKit.ms(round.started_at), minutes: round.duration&.in_minutes&.to_i,
        finished: round.finished_at.present?, byes: byes, tables: tables }
    end

    def table_facts(round, pod)
      pod.association(:round).target = round
      results = pod.current_results
      done = pod.report_status == :completed
      { number: pod.number, status: STATUS.fetch(pod.report_status, round.started? ? "playing" : "waiting"),
        extra: pod.extra_time.to_i, seats: pod.seatings.sort_by(&:order).map(&:event_participant_id),
        **(done ? result_facts(results) : { results: {}, winner: nil, draw: false, ended: nil }) }
    end

    # Only once the table is closed: a reported or disputed result is nobody's business yet.
    def result_facts(results)
      winner = results.find { |result| result.is_a?(Win) || result.is_a?(Advance) }
      { results: results.to_h { |result| [result.event_participant_id, result.type.underscore] },
        winner: winner&.event_participant_id, draw: winner.nil? && results.any?(Draw),
        ended: StreamKit.ms(results.map(&:created_at).max) }
    end

    # The whole cut's size on its first round, then the players still in it: "Top 40", "Top 16", the final.
    def cut_stages
      @cut_stages ||=
        begin
          pods = @event.rounds_info.dig(:top, :pods) || []
          pods.each.with_index.map do |tables, index|
            { number: @event.number_of_swiss_rounds + 1 + index, tables: tables, final: index == pods.size - 1,
              size: index.zero? ? cut_size : tables * Event::PREFERRED_POD_SIZE }
          end
        end
    end

    def cut_stage(number) = cut_stages.find { |stage| stage[:number] == number }

    # The places after the last swiss round, which are the seeds of the cut.
    def seeds
      return {} if hidden?

      StandingsSnapshot.where(event_id: @event.id, round_number: @event.number_of_swiss_rounds)
        .pluck(:event_participant_id, :rank).to_h
    end

    def participants = @participants ||= EventParticipant.standings_for(@event, avatars: true)

    # No place before the first round is closed: with nobody ahead, "18th" says nothing.
    def ranked = @ranked ||= hidden? || !started? ? [] : Feeds::Standings.ranked(@event, participants)

    def started? = @event.rounds.any? { |round| round.published? && round.finished_at.present? }

    def order = ranked.map(&:id)

    def people # rubocop:disable Metrics/AbcSize
      places = ranked.each.with_index(1).to_h { |participant, place| [participant.id, place] }
      colours = colours_of(participants.filter_map(&:commander_text))
      participants.reject(&:waitlisted?).to_h do |entry|
        row = person(entry, colours)
        row.merge!(record(entry, places[entry.id])) if places[entry.id] && !row[:private]
        [entry.id, row]
      end
    end

    def person(entry, colours) # rubocop:disable Metrics/CyclomaticComplexity
      user = entry.player&.user
      open = user.present? && user.profile_visible_to?(nil)
      { name: entry.name, country: user&.country, private: user.present? && !open, photo: (photo(user) if open),
        account: (user.id if open && user.show_results?), commander: entry.commander_text,
        colors: colours[entry.commander_text], gone: entry.dropped? }
    end

    def record(entry, place)
      { rank: place, points: entry.match_points, won: entry.number_of_wins, lost: entry.number_of_losses,
        drawn: entry.number_of_draws, rate: entry.win_rate && (entry.win_rate * 100).round }
    end

    def photo(user)
      return unless user.avatar.attached?

      Rails.application.routes.url_helpers.rails_representation_path(user.avatar.variant(:profile), only_path: true)
    end

    # { commander => "WUB" }, in the order the colours are written; from the art looked up once per name.
    def colours_of(names)
      CommanderArt.for(names).transform_values { |art| (COLOURS & Array(art&.colors)).join.presence }
    end
  end
end
