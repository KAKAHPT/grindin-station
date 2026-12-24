# frozen_string_literal: true

require_relative "laptop"

module Offline
  # One tournament played at random through the site's own services, as the organizer's controllers call them, with
  # copies taken for a laptop on the way and what the site looked like after every action. #difference lets the engine
  # play the same actions from each copy and tells the first thing that is not the same, or nil.
  # rubocop:disable-next Metrics, Rails/SkipsModelValidations, Naming/PredicateMethod -- straight rows and one branch per thing that can happen
  class Afternoon
    NAMES = ["João Conceição", "Zoë Ångström", "Íñigo Núñez", "Łukasz Żółć", "Øyvind Ærø", "李小龍", "Пётр", "🐉 Dragão",
             "Ana\u0301 Decomposed", %q(O'Neil "Q" \ #{b}), "ß", "  Two  spaces "].freeze
    POINTS = [{}, {}, { points_win: 5, points_draw: 1, points_bye: 5 }, { points_win: 3, points_bye: 3 },
              { points_win: 7, points_draw: 2, points_loss: 1, points_bye: 4 },
              { points_win: 1, points_draw: 1, points_loss: 1, points_bye: 1 }].freeze
    # What the site refuses too.
    REFUSALS = [Results::NotAllowed, ActiveRecord::RecordInvalid].freeze

    attr_reader :actions, :copies, :tournament

    # wants: any setting of the event, plus players:, ids: (-> { an id }), rates: { drop: 0.2, ... }.
    def initialize(seed, organizer:, **wants)
      @seed = seed
      @rng = Random.new(seed)
      @organizer = organizer
      @wants = wants
      @rates = { drop: 0.1, undo_drop: 0.25, correct: 0.2, undo_round: 0.06, draw: 0.25, swap: 0.08, fix: 0.08,
                 penalty: 0.03, time: 0.1, again: 0.05, copy: 0.04 }.merge(wants.delete(:rates) || {})
      @actions = []
      @expected = []
      @copies = {} # how many actions were done => the copy
    end

    def describe
      event = self.event
      "seed #{@seed}: #{@players} players, #{event.pairing_mode}, #{event.uneven_field}, " \
        "#{event.swiss_rounds_count} rounds, cut of #{event.top_cut_size}"
    end

    # Up to the last round's results: closing that one is the site's.
    def play!
      start!
      200.times do
        play_round
        return self if @over
      end
      raise "endless: #{describe}"
    end

    # The first difference between what the site made and what the engine makes from any of the copies.
    def difference(bundle: NoInternet::Bundle.text)
      copies.each do |done, copy|
        played = actions.drop(done)
        calls = [{ open: { copy: copy, everything: true } }, *played.map { |action| { act: action } }]
        answers = Laptop.answers(calls, bundle: bundle)
        # The copy itself opens, even when the action before it was one the site refused.
        wanted = [@expected[done].merge(ok: true), *@expected.drop(done + 1)]
        [nil, *played].zip(wanted, answers) do |action, want, answer|
          found = first_difference(want, answer)
          next unless found

          return "#{describe}\nfrom the copy after #{done} actions, at #{action || 'the copy itself'}:\n  #{found}"
        end
      end
      nil
    end

    # ---- what a test may also do by hand
    def start!
      create!
      event.update!(state: "swiss")
      @expected << { ok: true, **seen(whole: true) }
      copy!
    end

    def act(name, **fields)
      copy! if copies.size < 4 && chance(:copy)
      action = { "do" => name, **fields.transform_keys(&:to_s), "at" => Time.current.utc.iso8601(3) }
      ok = on_the_site(action)
      @actions << action
      # Everything is compared where the pairing can move; between those the fingerprint tells enough, and is quick.
      whole = %w[publish clock].exclude?(name) && (name != "result" || chance(0.05) || latest.finished_at.present?)
      @expected << { ok: ok, **seen(whole: whole) }
      ok
    end

    def copy! = @copies[actions.size] = NoInternet::Snapshot.build(tournament)
    def event = Tournament.find(tournament.id)
    def latest = event.rounds.max_by(&:number)
    def tables(round = latest) = round.pods.order(:number).to_a
    def seated(pod) = pod.seatings.map(&:event_participant_id)
    def playing = event.event_participants.enrolled.order(:id).ids
    def dropped = event.event_participants.where(dropped: true, left_waitlist: false).order(:id).ids

    def publish!
      act("publish", round: latest.number)
      act("clock", round: latest.number) if chance(0.5)
    end

    def result!(round, pod, type = nil, winner = pick(seated(pod)))
      cut = round.is_a?(SingleEliminationRound)
      type ||=
        if cut then pick(%w[Win Advance])
        elsif chance(:penalty) then "Penalty"
        else chance(:draw) ? "Draw" : "Win"
        end
      act("result", round: round.number, table: pod.number, type: type, winner: (winner unless type == "Draw"))
    end

    # Every table a result; a penalty alone leaves its table open. A cut of too few players has empty tables.
    def results!(round = latest)
      tables(round).reject { |pod| seated(pod).empty? }.shuffle(random: @rng).each_with_index do |pod, i|
        drop! if i == 1 && chance(:drop)
        time_called!(round, pod) || result!(round, pod)
        result!(round, pod) if chance(:again)
        result!(round, pod, round.is_a?(SingleEliminationRound) ? "Win" : "Draw") unless Pod.find(pod.id).finished?
      end
    end

    def close! = act("close", round: latest.number)
    def drop!(player = pick(playing)) = act("drop", player: player, reason: pick(%w[drop no_show]))
    def undo_drop!(player = pick(dropped)) = act("undo_drop", player: player)
    def undo_round! = act("undo_round", round: latest.number)
    def cut! = act("cut")

    private

    def chance(rate) = @rng.rand < (rate.is_a?(Symbol) ? @rates.fetch(rate) : rate)
    def pick(list) = (list[@rng.rand(list.size)] if list.any?)
    def uuid = [4, 2, 2, 2, 6].map { |size| @rng.bytes(size).unpack1("H*") }.join("-")

    def play_round
      round = latest
      return between_swiss_and_cut(round) if round.finished_at

      return if !round.published && before_publishing

      publish! unless latest.published
      act("close", round: latest.number) if chance(0.1) # refused: open tables
      results!
      return if undo_a_closed_round

      return @over = true if last?(latest)

      close!
    end

    def last?(round)
      return round.last_single_elimination_round? if round.is_a?(SingleEliminationRound)

      round.last_swiss_round? && event.number_of_single_elimination_rounds.zero?
    end

    def between_swiss_and_cut(round)
      correct!(round) if chance(:correct)
      drop! while chance(:drop) && playing.size > 4
      cut!
    end

    # true when the round itself went.
    def before_publishing
      drop! while chance(:drop) && playing.size > 4
      undo_drop! if dropped.any? && chance(:undo_drop)
      closed = event.rounds.finished.order(:number).to_a
      correct!(pick(closed)) if closed.any? && chance(:correct)
      swap! if chance(:swap)
      act("fix_table", player: pick(playing), table: pick([nil, 0, -1, 1, 2, 3])) if chance(:fix)
      undo_a_closed_round
    end

    # The round before is open again: a result changes, and it closes again. true when it was done.
    def undo_a_closed_round
      return false if latest.number == 1 || !chance(:undo_round)

      undo_round!
      correct!(latest)
      close!
    end

    def correct!(round)
      pod = pick(tables(round).select { |table| seated(table).any? })
      result!(round, pod, round.is_a?(SingleEliminationRound) ? "Win" : pick(%w[Win Win Draw])) if pod
    end

    def time_called!(round, pod)
      return if !round.is_a?(SingleEliminationRound) || Pod.find(pod.id).finished? || !chance(:time)

      act("time_called", round: round.number, table: pod.number)
      event.top_cut_timeout_rule == "highest_seed_advances"
    end

    def swap!
      seats = tables.flat_map { |pod| seated(pod).map { |player| [pod.number, player] } }
      return if seats.size < 2

      (table, player), (with_table, with_player) = seats.sample(2, random: @rng)
      act("swap", round: latest.number, table: table, player: player, with_table: with_table, with_player: with_player)
    end

    # ---- the event
    def create!
      @players = @wants.delete(:players) || @rng.rand(4..70)
      @ids = @wants.delete(:ids) || -> { uuid }
      @event_seed = @wants.delete(:seed) || @rng.rand(2**31)
      cuts = Tournaments::TopCut::SIZES.select { |size| size <= @players - 2 }
      wants = { pairing_mode: pick(Event::PAIRING_MODES), uneven_field: pick(Event::UNEVEN_FIELDS),
                swiss_rounds_count: @rng.rand(2..5), top_cut_size: cuts.any? && chance(0.7) ? pick(cuts) : 0,
                top_cut_timeout_rule: pick(Event::TOP_CUT_TIMEOUT_RULES), **pick(POINTS), **@wants }
      @tournament = Tournament.create!(id: uuid, name: "Taça de Évora", event_organizer: @organizer, state: :draft,
                                       start_time: Time.current, end_time: 1.day.from_now, **wants)
      add_players
      @tournament.update_columns(state: Tournament.states[:registration_closed], seed: @event_seed)
    end

    # Straight rows, for speed: some with an account, some with a fixed table, two on the waiting list.
    def add_players
      tables = (1..@players).to_a.sample(@players / 8, random: @rng)
      rows = Array.new(@players + 2) { |i| rows_of_player(i, fixed_table: tables[i], waiting: i >= @players) }
      User.insert_all!(rows.filter_map(&:first)) if rows.any?(&:first)
      Player.insert_all!(rows.map(&:second))
      EventParticipant.insert_all!(rows.map(&:third))
    end

    def rows_of_player(number, fixed_table:, waiting:)
      name = chance(0.4) ? "#{pick(NAMES)} #{number}" : "P#{number}"
      user = { id: uuid, name: name, email_address: "#{uuid}@example.com", password_digest: "x" } if chance(0.3)
      player = { id: uuid, key: "k-#{uuid}", guest_name: (name unless user), user_id: user&.fetch(:id) }
      entry = { id: @ids.call, event_id: @tournament.id, player_id: player[:id], waitlisted: waiting,
                waitlist_position: (number if waiting), fixed_table: (fixed_table unless waiting) }
      [user, player, entry]
    end

    # ---- an action on the site, with fresh records, as a request has them
    def on_the_site(action)
      Site.new(event, action).run
      true
    rescue *REFUSALS
      false
    end

    # What the site looks like now, in the words of the engine's state.
    def seen(whole:)
      event = self.event
      { fingerprint: NoInternet::Fingerprint.of(event), state: (SiteView.new(event).to_h if whole) }
    end

    def first_difference(want, answer)
      return "the engine failed: #{answer['detail']}" if answer["error"] == "fault"
      return "the site says #{want[:ok]}, the engine #{answer['ok']} #{answer['error']}" if want[:ok] != answer["ok"]

      found = apart(want[:state], answer["state"]) if want[:state]
      found || ("the fingerprints are not the same" if want[:fingerprint] != answer["fingerprint"])
    end

    # The first path where the engine does not have what the site has; it may have more.
    def apart(site, engine, path = "")
      pairs =
        case site
        when Hash then site.map { |key, value| [key, value, engine[key.to_s]] } if engine.is_a?(Hash)
        when Array then site.each_with_index.map { |value, i| [i, value, engine[i]] } if engine&.size == site.size
        when Float then [] if engine.is_a?(Numeric) && (site - engine).abs < 1e-9
        else [] if site == engine
        end
      return "#{path}: site #{site.inspect[0, 200]}, engine #{engine.inspect[0, 200]}" unless pairs

      pairs.each { |key, *both| apart(*both, "#{path}/#{key}")&.then { |found| return found } }
      nil
    end

    # As Organizer::RoundsController, ResultsController, EventParticipantsController, SeatingsController and
    # TournamentsController do it.
    class Site
      def initialize(event, action)
        @event = event
        @action = action
      end

      def run = send(:"do_#{@action['do']}")

      private

      def round = @event.rounds.find_by!(number: @action["round"])
      def pod(key = "table") = round.pods.find_by!(number: @action[key])
      def player = @event.event_participants.find(@action["player"])

      def do_publish = round.update!(published: true)
      def do_clock = round.update!(started_at: Time.zone.now)
      def do_cut = @event.update!(state: "single_elimination")
      def do_drop = Registrations::Drop.call(participant: player, by: nil, reason: @action["reason"])
      def do_undo_drop = Registrations::UndoDrop.call(participant: player)
      def do_undo_round = Round.transaction { Rounds::Undo.call(@event, round) }
      def do_fix_table = player.update!(fixed_table: @action["table"])

      def do_close
        round = self.round
        raise Results::NotAllowed, "closed, or tables open" if round.past? || !round.closable?

        round.update!(finished_at: Time.zone.now)
      end

      def do_result
        pod = self.pod
        winner = pod.event_participants.find(@action["winner"]) if @action["winner"]
        pod.with_lock do
          Events::SubmitResultJob.perform_now(type: @action["type"], event_participant: winner, round: pod.round,
                                              pod: pod, by: nil)
          pod.clear_report_state!
        end
      end

      def do_time_called
        pod = self.pod
        Pod.transaction do
          Results::Timeout.call(pod: pod, by: nil)
          pod.clear_report_state! if @event.top_cut_timeout_rule == "highest_seed_advances"
        end
      end

      def do_swap
        from = pod.seatings.find_by!(event_participant_id: @action["player"])
        to = pod("with_table").seatings.find_by!(event_participant_id: @action["with_player"])
        to.event_participant_id, from.event_participant_id = from.event_participant_id, to.event_participant_id
        [to, from].each { |seating| seating.assign_attributes(assigned_by: "manual", cost: nil) }
        Seating.transaction { [to, from].each(&:save!) }
      end
    end

    # The site's records, read in the shape of Offline::View (offline/engine.rb), as far as the site has it.
    class SiteView
      def initialize(event)
        @event = event
        @field = EventParticipant.standings_for(event)
        @names = @field.to_h { |player| [player.id, player.name] }
      end

      def to_h
        { event: { id: @event.id, name: @event.name, state: @event.state },
          rounds: rounds.map { |round| round_row(round) }, standings: standings, players: players }
      end

      private

      def rounds = @event.rounds.order(:number).preload(:results, pods: :seatings)

      def round_row(round)
        results = round.results.to_h { |result| [result.event_participant_id, result.type] }
        { number: round.number, kind: round.is_a?(SwissRound) ? "swiss" : "cut", published: round.published,
          byes: round.ranked_byes.map(&:event_participant_id),
          tables: round.pods.sort_by(&:number).map do |pod|
            { number: pod.number, size: pod.size, extra_time: pod.extra_time,
              open: ("no_result" unless pod.finished?),
              seats: pod.seatings.sort_by(&:order).map do |seat|
                { seat: seat.order, player: seat.event_participant_id, name: @names[seat.event_participant_id],
                  result: results[seat.event_participant_id] }
              end }
          end }
      end

      def standings
        Feeds::Standings.ranked(@event, @field).each.with_index(1).map do |player, place|
          { place: place, player: player.id, name: player.name, points: player.match_points,
            wins: player.number_of_wins, losses: player.number_of_losses, draws: player.number_of_draws,
            byes: player.number_of_byes, owr: player.opponents_win_rate, beaten: player.opponents_beaten,
            unique: player.unique_opponents, seats: player.seat_counts.values }
        end
      end

      def players
        out = EventParticipant.knocked_out_ids(@field.map(&:id))
        @field.reject { |player| player.waitlisted? || player.left_waitlist }.to_h do |player|
          status = out.include?(player.id) ? "out" : "playing"
          [player.id, { name: player.name, status: player.dropped ? "dropped" : status, points: player.match_points }]
        end
      end
    end
  end
end
