# frozen_string_literal: true

module StreamKit
  # The practice event: an organizer tries the whole kit, on any day, with invented players. The same shape as
  # StreamKit::Facts. Round 4 of 6 is being played; its clock starts again when it runs out.
  module Practice
    NOTHING = { name: nil, slug: nil, city: nil, players: 0, over: false, finished: false, started: false,
                hidden: false, swiss_rounds: 0, cut_size: 0, next_event: nil,
                rounds: [], cut: [], seeds: {}, people: {}, order: [] }.freeze
    MINUTES = 75
    PLAYERS = [
      ["Marta Reis", "PT", "Kinnan, Bonder Prodigy", "UG"],
      ["Iker Zabala", "ES", "Tymna the Weaver / Kraum, Ludevic's Opus", "WUBR"],
      ["Luca Ferri", "IT", "Rograkh, Son of Rohgahh / Silas Renn, Seeker Adept", "UBR"],
      ["Chloé Marchand", "FR", "Sisay, Weatherlight Captain", "WUBRG"],
      ["Nuno Prata", "PT", "Najeela, the Blade-Blossom", "WUBRG"],
      ["Amélie Roux", "FR", "Thrasios, Triton Hero / Tymna the Weaver", "WUBG"],
      ["Jonas Weber", "DE", "Magda, Brazen Outlaw", "R"],
      ["Elena Ruiz", "ES", "Kraum, Ludevic's Opus / Tymna the Weaver", "WUBR"],
      ["Paul Noir", "FR", "Etali, Primal Conqueror", "RG"],
      ["Nora Lind", "SE", "Kenrith, the Returned King", "WUBRG"],
      ["Diogo Faria", "PT", "Winota, Joiner of Forces", "WR"],
      ["Pablo Soler", "ES", "Yuriko, the Tiger's Shadow", "UB"],
      ["Mats de Vries", "NL", "Ob Nixilis, Captive Kingpin", "BR"],
      ["Inês Moura", "PT", "Krark, the Thumbless / Silas Renn, Seeker Adept", "UBR"],
      ["Dario Conti", "IT", "Tivit, Seller of Secrets", "WUB"],
      ["Kacper Nowak", "PL", "Malcolm, Keen-Eyed Navigator / Vial Smasher the Fierce", "UBR"]
    ].freeze
    # Seats of each round, by place in the list above; the winner's place in the table, or nil for a draw.
    ROUNDS = [
      [[[4, 9, 14, 3], 0], [[5, 8, 13, 2], 0], [[6, 11, 12, 1], 0], [[0, 7, 10, 15], 0]],
      [[[4, 5, 6, 0], 0], [[7, 8, 9, 10], 0], [[1, 2, 3, 11], 0], [[12, 13, 14, 15], nil]],
      [[[4, 7, 1, 12], 0], [[0, 5, 8, 11], 0], [[6, 9, 13, 2], 0], [[3, 10, 14, 15], 0]],
      [[[4, 5, 6, 7], nil], [[0, 1, 2, 3], nil], [[8, 9, 10, 11], 2], [[12, 13, 14, 15], nil]]
    ].freeze
    CAREER = { events: 14, won: 2, cuts: 6, rate: 31, games: 71,
               seats: [[1, 38, 18], [2, 33, 18], [3, 28, 18], [4, 24, 17]] }.freeze

    extend self

    def facts(now: Time.current)
      { name: I18n.t("stream_kit.practice.name"), slug: nil, city: "Lisbon", players: PLAYERS.size, over: false,
        finished: false,
        started: true, hidden: false, swiss_rounds: 6, cut_size: 4, next_event: nil, rounds: rounds(now), cut: [],
        seeds: {}, people: people, order: order }
    end

    def id(index) = "practice-#{index + 1}"

    def rounds(now)
      ROUNDS.each.with_index(1).map do |tables, number|
        running = number == ROUNDS.size
        { id: "practice-round-#{number}", number: number, kind: "swiss", size: nil, final: false,
          started_at: StreamKit.ms(now) - (StreamKit.ms(now) % (MINUTES * 60_000)), minutes: MINUTES,
          finished: !running, byes: [], tables: tables.each.with_index(1).map { |row, at| table(row, at, running) } }
      end
    end

    # In the round being played only the third table is finished.
    def table((seats, winner), number, running) # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
      done = !running || winner.present?
      ids = seats.map { |seat| id(seat) }
      { number: number, status: done ? "completed" : "playing", extra: 0, seats: ids,
        results: done ? ids.each_with_index.to_h { |pid, at| [pid, result(winner, at)] } : {},
        winner: (ids[winner] if done && winner), draw: done && winner.nil?, ended: (number if done) }
    end

    def result(winner, at)
      return "draw" if winner.nil?

      winner == at ? "win" : "loss"
    end

    # Points as the site counts them (7, 1, 0), over the three finished rounds.
    def records
      @records ||=
        PLAYERS.each_index.to_h do |index|
          results =
            ROUNDS.first(3).filter_map do |tables|
              seats, winner = tables.find { |row, _| row.include?(index) }
              result(winner, seats.index(index)) if seats
            end
          [index, results.tally]
        end
    end

    def points(index) = (records[index].fetch("win", 0) * 7) + records[index].fetch("draw", 0)

    def places = @places ||= PLAYERS.each_index.sort_by { |index| [-points(index), index] }

    def order = places.map { |index| id(index) }

    def people # rubocop:disable Metrics/AbcSize
      PLAYERS.each_with_index.to_h do |(name, country, commander, colors), index|
        tally = records[index]
        won, lost, drawn = tally.values_at("win", "loss", "draw").map(&:to_i)
        [id(index), { name: name, country: country, photo: nil, account: nil, career: CAREER, commander: commander,
                      colors: colors, gone: false, rank: places.index(index) + 1, points: points(index), won: won,
                      lost: lost, drawn: drawn, rate: (won * 100.0 / tally.values.sum).round }]
      end
    end
  end
end
