# frozen_string_literal: true

module NoInternet
  # The tournament as it ended on the computer (Fingerprint.data), sent with the log: what a person is shown when the
  # site differs, and what is written when they choose this computer. Read strictly; its code must be the log's last.
  class Played # rubocop:disable Metrics/ClassLength -- one short rule per method
    include Shape

    MAX_PLAYERS = 5000
    ROUND = %w[number type published started closed tables results].freeze
    TABLE = %w[number size seats].freeze
    TYPES = %w[SwissRound SingleEliminationRound].freeze
    SWISS_RESULTS = %w[Win Loss Draw Penalty].freeze
    CUT_RESULTS = %w[Advance Eliminated Penalty].freeze
    # A player may have any table the site let the organizer type, one that is not there too.
    FIXED_TABLES = 1..((2**31) - 1)

    attr_reader :data

    def initialize(data, code:)
      keys!(data, %w[event players rounds], what: "played")
      keys!(data["event"], Fingerprint::EVENT.map(&:to_s), what: "played event")
      players!(data["players"])
      list!(data["rounds"], Log::MAX_ROUNDS, "rounds").each { |round| round!(round) }
      @data = put_in_order(data)
      fail!("played") unless Fingerprint.digest(@data) == code
    end

    def rounds = data["rounds"]
    def players = data["players"]
    def state = data.dig("event", "state")

    # Why it cannot be written over the site's version, as a key; nil when it can. Only what the rules of a tournament
    # allow gets through: nothing the file says about points or places is even there. Whatever the site itself makes
    # must get through too, or the organizer could only throw away what was played: a player knocked out by a later
    # correction keeps the table they had in the next cut round, and a cut with hardly anyone left has empty tables.
    def problem(event, site) # rubocop:disable Metrics/AbcSize,Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity -- one line per rule
      return event.state unless NoInternet.fits?(event)
      return "settings" unless data["event"].except("state") == site["event"].except("state")
      return "players" unless players.keys == site["players"].keys && fixed_tables_apart?
      return "rounds" unless rounds_in_order?(event)

      "tables" unless rounds.all? { |round| tables_fair?(round) && results_legal?(round) }
    end

    private

    def players!(list)
      fail!("players") unless list.is_a?(Hash) && list.size <= MAX_PLAYERS
      list.each do |id, player|
        uuid!(id, "player")
        keys!(player, %w[dropped fixed_table], what: "player")
        bool!(player["dropped"], "dropped")
        whole!(player["fixed_table"], FIXED_TABLES, "fixed_table") unless player["fixed_table"].nil?
      end
    end

    def round!(round) # rubocop:disable Metrics/AbcSize -- one line per field
      keys!(round, ROUND, what: "round")
      whole!(round["number"], 1..Log::MAX_ROUNDS, "round")
      one_of!(round["type"], TYPES, "round type")
      %w[published started closed].each { |key| bool!(round[key], key) }
      list!(round["tables"], Log::MAX_TABLES, "tables").each { |table| table!(table) }
      results = round["results"]
      fail!("results") unless results.is_a?(Hash) && results.size <= MAX_PLAYERS
      results.each { |id, type| uuid!(id, "result") && one_of!(type, SWISS_RESULTS | CUT_RESULTS, "result") }
    end

    def table!(table)
      keys!(table, TABLE, what: "table")
      whole!(table["number"], 1..Log::MAX_TABLES, "table")
      whole!(table["size"], 0..Event::PREFERRED_POD_SIZE, "table size") # 0: made again when nobody was left
      list!(table["seats"], table["size"], "seats").each { |id| uuid!(id, "seat") }
    end

    # The same tournament always gives the same code, in whatever order its parts came.
    def put_in_order(data)
      Fingerprint.compose(
        settings: data["event"].values_at(*Fingerprint::EVENT.map(&:to_s)),
        players: data["players"].map { |id, player| [id, player["dropped"], player["fixed_table"]] },
        rounds: data["rounds"].map { |round| round_in_order(round) }
      )
    end

    def round_in_order(round)
      { number: round["number"], type: round["type"], published: round["published"],
        started_at: round["started"] || nil, finished_at: round["closed"] || nil, results: round["results"].to_a,
        tables: round["tables"].map { |table| table_in_order(table) } }
    end

    def table_in_order(table)
      [table["number"], table["size"], table["seats"].map.with_index(1) { |id, seat| [seat, id] }]
    end

    def fixed_tables_apart?
      fixed = players.values.filter_map { |player| player["fixed_table"] }
      fixed.uniq.size == fixed.size
    end

    # 1, 2, 3…, the swiss first and then the cut, every one closed but the last, and that one never the end of the
    # tournament: the site closes it.
    def rounds_in_order?(event) # rubocop:disable Metrics/AbcSize,Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity -- one line per rule
      swiss, cut = rounds.partition { |round| round["type"] == "SwissRound" }
      rounds.pluck("number") == [*1..rounds.size] && rounds == swiss + cut && swiss.any? &&
        swiss.size <= event.number_of_swiss_rounds && cut.size <= event.number_of_single_elimination_rounds &&
        (cut.any? ? cut_after_all_swiss?(event, swiss) : state == "swiss") && closed_but_the_last?(event, cut)
    end

    def cut_after_all_swiss?(event, swiss) = state == "single_elimination" && swiss.size == event.number_of_swiss_rounds

    def closed_but_the_last?(event, cut)
      *before, last = rounds
      before.all? { |round| round["published"] && round["closed"] } &&
        (!last["closed"] || waits_for_the_cut?(event, last, cut)) && (last["published"] || !last["started"])
    end

    def waits_for_the_cut?(event, last, cut)
      cut.empty? && last["published"] && last["number"] == event.number_of_swiss_rounds &&
        event.number_of_single_elimination_rounds.positive?
    end

    # Numbered 1, 2, 3…, nobody twice in a round, tables of 3 or 4 (a field too small for that has one table).
    def tables_fair?(round) # rubocop:disable Metrics/AbcSize
      tables = round["tables"]
      seated = tables.flat_map { |table| table["seats"] }
      tables.any? && tables.pluck("number") == [*1..tables.size] && seated.uniq.size == seated.size &&
        (seated + round["results"].keys - players.keys).empty? && tables.all? { |table| size_fair?(round, table) }
    end

    # A cut table keeps its size when fewer players than places are left, even with none.
    def size_fair?(round, table)
      return table["size"] == Event::PREFERRED_POD_SIZE if cut?(round)

      table["seats"].size == table["size"] && (table["size"] >= Event::SMALLER_POD_SIZE || round["tables"].one?)
    end

    def cut?(round) = round["type"] == "SingleEliminationRound"

    def results_legal?(round)
      seated = round["tables"].flat_map { |table| table["seats"] }
      unseated = round["results"].except(*seated).values
      (unseated - (cut?(round) ? %w[Advance Eliminated] : %w[Advance])).empty? &&
        round["tables"].all? { |table| table_legal?(round, round["results"].slice(*table["seats"]).values, table) }
    end

    # A whole result, or a part of one while the round is open: a penalty may stand alone already, and one taken back
    # leaves its seat free beside the others' results (Infraction).
    def table_legal?(round, results, table)
      return false if results.any? && !round["published"]
      return !round["closed"] && part_of_a_result?(round, results) if results.size < table["seats"].size
      return true if table["seats"].empty?

      cut?(round) ? cut_result?(results) : swiss_result?(results)
    end

    def part_of_a_result?(round, results)
      kinds = cut?(round) ? [%w[Advance Eliminated]] : [%w[Win Loss], %w[Draw]]
      results.count { |type| type.in?(%w[Win Advance]) } <= 1 &&
        kinds.any? { |types| (results - types - ["Penalty"]).empty? }
    end

    def cut_result?(results)
      (results - CUT_RESULTS).empty? && (results.count("Advance") == 1 || results.include?("Penalty")) &&
        results.count("Advance") <= 1
    end

    # One winner and the others lose, or everyone draws; a penalty can take anyone's place.
    def swiss_result?(results)
      wins, draws, losses, penalties = %w[Win Draw Loss Penalty].map { |type| results.count(type) }
      return false unless (results - SWISS_RESULTS).empty? && wins <= 1

      wins == 1 ? draws.zero? : losses.zero? || (draws.zero? && penalties.positive?)
    end
  end
end
