# frozen_string_literal: true

module NoInternet
  # Where the site's version and the computer's differ, as data a page can say in words: a list of hashes, each with its
  # "kind", the round and table it is about, and "site" / "computer" with what each has (players by the event's names).
  #
  #   {"kind"=>"state"}                                   swiss / single_elimination / …
  #   {"kind"=>"only_site"|"only_computer", "round"=>5}   a round the other does not have
  #   {"kind"=>"stage", "round"=>5}                       not_published / published / started / closed
  #   {"kind"=>"seats", "round"=>5, "table"=>2}           the names in seat order, nil without that table
  #   {"kind"=>"byes", "round"=>5}                        the names with no table
  #   {"kind"=>"result", "round"=>5, "table"=>2}          {"type"=>"Win"|"Draw"|"Advance"|…, "winner"=>name}, or nil
  #   {"kind"=>"penalty", "round"=>5, "player"=>name}     a match loss or a disqualification: true / false
  #   {"kind"=>"player", "player"=>name}                  playing / dropped
  #   {"kind"=>"fixed_table", "player"=>name}             a table number or nil
  class Compare # rubocop:disable Metrics/ClassLength
    SHOWN = 60

    def initialize(event, site:, computer:)
      @event = event
      @site = site
      @computer = computer
    end

    # Everything that differs.
    def all
      both = in_both { |*round| stage(*round) + tables(*round) + results(*round) }
      shown(state + penalties + players + only_one_has + both)
    end

    # Only who sits where, in the rounds both have.
    def seats = shown(in_both { |*round| tables(*round) })

    private

    def shown(list)
      list.size > SHOWN ? list.first(SHOWN) + [{ "kind" => "more", "count" => list.size - SHOWN }] : list
    end

    def difference(kind, site, computer, **about)
      return [] if site == computer

      [{ "kind" => kind, **about.stringify_keys, "site" => site, "computer" => computer }]
    end

    def state = difference("state", @site.dig("event", "state"), @computer.dig("event", "state"))

    # What judges did on the site meanwhile, which the computer's version undoes: a penalty given there no longer counts
    # in the results, or one taken back counts again with nothing behind it (Infraction).
    def penalties
      site, computer = [@site, @computer].map { |version| penalised(version) }
      standing = standing_penalties
      given = (standing & site) - computer
      taken_back = computer - standing - site
      (given + taken_back).sort.map do |round, id|
        there = given.include?([round, id])
        { "kind" => "penalty", "round" => round, "player" => name(id), "site" => there, "computer" => !there }
      end
    end

    # [[round, player id], ...], as the two under it.
    def penalised(version)
      version["rounds"].flat_map do |round|
        round["results"].filter_map { |id, type| [round["number"], id] if type == "Penalty" }
      end
    end

    def standing_penalties
      entries = @event.event_participants.pluck(:player_id, :id).to_h
      given = Infraction.where(event_id: @event.id, penalty: %i[match_loss disqualification])
      given.joins(pod: :round).pluck("rounds.number", :player_id).map { |round, id| [round, entries[id]] }
    end

    def players # rubocop:disable Metrics/AbcSize
      (@site["players"].keys | @computer["players"].keys).flat_map do |id|
        versions = [@site, @computer].map { |version| version["players"].fetch(id, {}) }
        difference("player", *versions.map { |player| place_of(player) }, player: name(id)) +
          difference("fixed_table", *versions.pluck("fixed_table"), player: name(id))
      end
    end

    # absent: added on the site after the computer took its copy (a late player).
    def place_of(player)
      return "absent" if player.empty?

      player["dropped"] ? "dropped" : "playing"
    end

    def rounds
      @rounds ||= [@site, @computer].map { |version| version["rounds"].index_by { |round| round["number"] } }
    end

    def only_one_has
      site, computer = rounds.map(&:keys)
      (site - computer).map { |number| { "kind" => "only_site", "round" => number } } +
        (computer - site).map { |number| { "kind" => "only_computer", "round" => number } }
    end

    # number, the site's round, the computer's.
    def in_both
      site, computer = rounds
      (site.keys & computer.keys).sort.flat_map { |number| yield(number, site[number], computer[number]) }
    end

    def stage(number, *versions) = difference("stage", *versions.map { |round| stage_of(round) }, round: number)

    def stage_of(round)
      return "closed" if round["closed"]
      return "started" if round["started"]

      round["published"] ? "published" : "not_published"
    end

    def tables(number, *versions) = seats_of(number, *versions) + byes(number, *versions)

    def seats_of(number, *versions) # rubocop:disable Metrics/AbcSize
      site, computer = versions.map { |round| round["tables"].to_h { |table| [table["number"], table["seats"]] } }
      (site.keys | computer.keys).sort.flat_map do |table|
        there, here = [site[table], computer[table]].map { |seats| seats && names(seats) }
        difference("seats", there, here, round: number, table: table)
      end
    end

    def byes(number, *versions)
      difference("byes", *versions.map { |round| names(round["results"].keys - seated(round)).sort }, round: number)
    end

    def seated(round) = round["tables"].flat_map { |table| table["seats"] }

    # Of the tables both have with the same players: of the others the seats already say it.
    def results(number, site, computer)
      (site["tables"] & computer["tables"]).flat_map do |table|
        versions = [site, computer].map { |round| result_of(round["results"].slice(*table["seats"])) }
        difference("result", *versions, round: number, table: table["number"])
      end
    end

    # types: of the players at one table.
    def result_of(types)
      return if types.empty?

      winner = types.key("Win") || types.key("Advance")
      penalties = names(types.select { |_, type| type == "Penalty" }.keys)
      { "type" => types[winner] || types.values.without("Penalty").first || "Penalty",
        "winner" => winner && name(winner), "penalties" => penalties.presence }.compact
    end

    def names(ids) = ids.map { |id| name(id) }

    def name(id) = labels.fetch(id, "?")

    def labels
      @labels ||=
        @event.event_participants.includes(:event, player: :user).to_h do |participant|
          [participant.id, participant.name]
        end
    end
  end
end
