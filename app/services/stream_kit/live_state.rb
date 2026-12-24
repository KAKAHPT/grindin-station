# frozen_string_literal: true

module StreamKit
  # Everything the page in OBS needs, for every screen at once: changing the scene by hand in OBS, or losing the net,
  # never leaves a screen without its data. Read by StreamKit::LiveController and shown again in the dock.
  class LiveState # rubocop:disable Metrics/ClassLength -- one short method per screen
    STANDINGS = 16

    def initialize(kit, state: nil, facts: nil, look: nil)
      @kit = kit
      @facts = facts || Source.for(kit)
      @look = look || kit.brand_for
      @state = state || Stage.of(kit)
    end

    attr_reader :facts, :look, :state

    def to_h # rubocop:disable Metrics/AbcSize
      { version: @kit.version, seq: state["seq"], screen: state["screen"], layout: state["layout"],
        lang: look.language, brand: brand, event: event,
        clock: clock_of(round, site_table), latest_clock: latest_clock, table: table, ticker: ticker,
        casters: state["casters"].map { |caster| caster.slice("name", "handle", "source") },
        names_until: state["names_until"], player: player, road: road, standings: standings, cut: cut,
        champion: champion, countdown: state.slice("starting", "break") }
    end

    def brand # rubocop:disable Metrics/AbcSize
      { name: look.name, logo: path(look.logo), colour: look.colour, link: look.link,
        background: path(look.background), starting: look.starting_text, break: look.break_text, end: look.end_text,
        sponsors: sponsors }
    end

    def sponsors
      pictures = { logo_attachment: { blob: { variant_records: { image_attachment: :blob } } } }
      @kit.sponsors.includes(pictures).map do |sponsor|
        { id: sponsor.id, name: sponsor.name, logo: (path(sponsor.logo.variant(:bar)) if sponsor.logo.attached?) }
      end
    end

    # The table's round (it stays when the next round comes out; nil once undone), else the latest.
    def round = state["table"] ? table_round : latest

    def latest = facts[:rounds].last

    def table_round
      id = state.dig("table", "round_id")
      facts[:rounds].find { |candidate| candidate[:id] == id } if id
    end

    # The table as it is now on the site; nil when its round or its number is gone.
    def site_table
      return unless state["table"] && table_round

      table_round[:tables].find { |candidate| candidate[:number] == state["table"]["number"] }
    end

    def event # rubocop:disable Metrics/AbcSize
      { name: look.name, city: facts[:city], players: facts[:players], swiss_rounds: facts[:swiss_rounds],
        cut_size: facts[:cut_size], next_event: facts[:next_event], started: facts[:started], over: facts[:over],
        round: heading(round), latest: heading(latest), rounds_done: rounds_done }
    end

    def heading(row)
      row && { **row.slice(:number, :kind, :size, :final, :finished), started: row[:started_at].present? }
    end

    def rounds_done = facts[:rounds].count { |row| row[:kind] == "swiss" && row[:finished] }

    # "After round 4": only while the places are the swiss ones.
    def after_round = (rounds_done unless facts[:finished] || latest&.dig(:kind) == "cut")

    # down (ends_at), up (started_at, the final has no limit), still (left: not started yet) or none. table: the one on
    # stream, whose extra time counts and whose end stops it.
    def clock_of(row, table = nil) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
      return { kind: "none" } if row.nil? || row[:finished] || table&.dig(:status) == "completed"

      minutes = row[:minutes] && (row[:minutes] + table.to_h[:extra].to_i)
      if row[:started_at].nil? then minutes ? { kind: "still", left: minutes * 60_000 } : { kind: "none" }
      elsif minutes then { kind: "down", ends_at: row[:started_at] + (minutes * 60_000) }
      else { kind: "up", started_at: row[:started_at] }
      end
    end

    # The screens without the table count the latest round; the same time as the table's while it is of that round.
    def latest_clock
      clock_of(latest, (site_table if table_round == latest && site_table&.dig(:status) != "completed"))
    end

    # Who sits there now. A round undone, or paired again, keeps the names that were on stream until the dock puts the
    # table back; life shows only while the same people sit there.
    def table # rubocop:disable Metrics/AbcSize
      return unless state["table"]

      now = site_table
      ids = now ? now[:seats] : state["table"]["seats"]
      steady = ids.sort == state["table"]["seats"].sort
      { number: state["table"]["number"], rotate: state["rotate"], life_on: state["life_on"] && steady,
        done: now&.dig(:status) == "completed", draw: now&.dig(:draw) || false,
        seats: ids.each.with_index(1).map { |id, seat| seat(id, seat, now) } }
    end

    def seat(id, number, now)
      person(id).merge(seat: number, life: state["life"][id], winner: now.present? && now[:winner] == id)
    end

    # A person as the stream shows them: the site's data, what the dock corrected, less what the settings hide.
    def person(id) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
      row = facts[:people][id] || { name: "?" }
      edit = state["edits"][id].to_h
      commander = edit["commander"] || row[:commander]
      { id: id, name: edit["name"] || row[:name],
        country: (edit["country"] || row[:country] if look.show?(:flags)),
        photo: (row[:photo] if look.show?(:photos)),
        commander: (commander if look.show?(:commanders)),
        colors: (row[:colors] if look.show?(:commanders) && edit["commander"].nil?),
        **(look.show?(:standing) ? row.slice(:rank, :points) : {}) }
    end

    # The latest table closed in the round being played, for the bar.
    def ticker # rubocop:disable Metrics/AbcSize
      latest = facts[:rounds].last or return
      ended = latest[:tables].select { |row| told?(row) && row[:number] != live_number(latest) }
      table = ended.max_by { |row| row[:ended].to_i } or return
      { table: table[:number], winner: (person(table[:winner])[:name] if table[:winner]), draw: table[:draw] }
    end

    # A closed table with something to say: a winner who got a penalty afterwards leaves neither, and the result of a
    # private profile is not told.
    def told?(row) = row[:status] == "completed" && (row[:draw] || (row[:winner] && !private?(row[:winner])))

    def private?(id) = facts[:people].dig(id, :private) || false

    def live_number(latest) = (state.dig("table", "number") if state.dig("table", "round_id") == latest[:id])

    def player # rubocop:disable Metrics/AbcSize
      id = state["player_id"]
      return unless id && facts[:people].key?(id)

      row = facts[:people][id]
      return person(id).merge(private: true) if row[:private]

      person(id).merge(record(row, id), after_round: after_round, players: facts[:players], career: career(row),
                                        now: playing_now(id))
    end

    # The standings count the swiss; in the cut its tables count too, as on the site's Metagame.
    def record(row, id) # rubocop:disable Metrics/AbcSize
      return {} unless look.show?(:standing) && row[:won]

      won, lost = cut_tables(id).partition { |table| table[:winner] == id }.map(&:size)
      return row.slice(:won, :lost, :drawn, :rate) if (won + lost).zero?

      figures = { won: row[:won] + won, lost: row[:lost] + lost, drawn: row[:drawn] }
      figures.merge(rate: (100.0 * figures[:won] / figures.values.sum).round)
    end

    # The closed tables of the cut this player sat at.
    def cut_tables(id)
      facts[:rounds].select { |row| row[:kind] == "cut" }.flat_map { |row| row[:tables] }
        .select { |table| table[:winner] && table[:seats].include?(id) }
    end

    def career(row) = row[:career] || Career.for(row[:account])

    # The table this player sits at in the round being played: {number, others}.
    def playing_now(id)
      latest = facts[:rounds].last
      return if latest.nil? || latest[:finished]

      table = latest[:tables].find { |row| row[:seats].include?(id) } or return
      { number: table[:number], others: others(latest, table, id) }
    end

    # Each published round of the player on screen: {name, table, seat, others, result, points}.
    def road
      id = state["player_id"]
      return unless id && facts[:people].key?(id) && !private?(id)

      facts[:rounds].filter_map { |row| step(row, id) }
    end

    def step(row, id)
      heading = row.slice(:number, :kind, :size, :final)
      table = row[:tables].find { |candidate| candidate[:seats].include?(id) }
      return (heading.merge(result: "bye", others: []) if row[:byes].include?(id)) unless table

      heading.merge(table: table[:number], seat: table[:seats].index(id) + 1,
                    others: others(row, table, id), result: outcome(table, id, row))
    end

    # Who else sat there. Beside a table and a result, the name of a private profile would tell how it went for that
    # player: it is left out, unless the table is the one on stream.
    def others(round, table, id)
      on_stream = round == table_round && table[:number] == state.dig("table", "number")
      (table[:seats] - [id]).map { |other| private?(other) && !on_stream ? { private: true } : person(other) }
    end

    def outcome(table, id, row)
      return table[:results][id] || "none" if table[:status] == "completed"

      row[:finished] ? "none" : "playing"
    end

    # nil when the organizer hides the standings until the end.
    def standings # rubocop:disable Metrics/AbcSize
      return if facts[:order].empty?

      rows =
        facts[:order].first(STANDINGS).map do |id|
          person(id).merge(facts[:people][id].slice(:rank, :points, :rate), on_table: on_table?(id))
        end
      { rows: rows, after_round: after_round, cut_size: (facts[:cut_size] if after_round) }
    end

    # Sitting at the table on stream now.
    def on_table?(id)
      table_round.present? && table_round == latest && !latest[:finished] && site_table.to_h[:seats].to_a.include?(id)
    end

    # {stages: [{size, final, tables: [{number, status, seats: [{…, seed, winner}]}], byes,
    # coming (tables not made yet)}]}
    def cut
      return if facts[:rounds].none? { |row| row[:kind] == "cut" }

      { size: facts[:cut_size], stages: facts[:cut].map { |stage| cut_stage(stage) } }
    end

    def cut_stage(stage) # rubocop:disable Metrics/AbcSize
      row = facts[:rounds].find { |candidate| candidate[:kind] == "cut" && candidate[:number] == stage[:number] }
      heading = stage.slice(:size, :final)
      return { **heading, coming: stage[:tables], tables: [], byes: [] } unless row

      { **heading, coming: 0, finished: row[:finished], byes: row[:byes].map { |id| seeded(id) },
                   tables: row[:tables].map do |table|
                     { number: table[:number], status: table[:status],
                       seats: table[:seats].map { |id| seeded(id).merge(winner: table[:winner] == id) } }
                   end }
    end

    def seeded(id) = person(id).slice(:id, :name, :country).merge(seed: seed(id))

    def seed(id) = (facts[:seeds][id] unless private?(id))

    def champion
      id = Champion.of(facts) or return
      row = facts[:people][id]
      person(id).merge(record(row, id), seed: seed(id), players: facts[:players])
    end

    private

    # A picture's address on this site, never the whole address (the overlay may be on another host).
    def path(picture)
      picture && Rails.application.routes.url_helpers.rails_representation_path(picture, only_path: true)
    end
  end
end
