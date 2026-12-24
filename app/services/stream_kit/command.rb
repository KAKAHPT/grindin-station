# frozen_string_literal: true

module StreamKit
  # One press in the dock. Under the kit's lock it checks the command, changes the state, keeps the one before for Undo
  # and tells everyone looking. A dock that did not see the last change sends an old `rev` and gets Stale: the first
  # press stays, the second person looks again. Life changes are small and frequent: they never collide nor undo.
  class Command # rubocop:disable Metrics/ClassLength -- one short method per button
    class Refused < StandardError; end
    class Stale < StandardError; end

    HISTORY = 10
    LIFE_RANGE = (-99..999)
    COUNTDOWN_MAX = 180
    NAMES_FOR = 8.seconds
    FREE = %w[life].freeze
    KINDS = %w[show take layout life life_on rotate player countdown casters names edit hide undo].freeze
    EDIT_LIMITS = { "name" => 60, "country" => 2, "commander" => 80 }.freeze

    def self.call(...) = new(...).call

    def initialize(kit, name, params = {}, by: nil)
      @kit = kit
      @name = name.to_s
      @params = params.to_h.with_indifferent_access
      @by = by
    end

    # @return [StreamKit::Kit] with its new state
    def call # rubocop:disable Metrics/MethodLength
      raise Refused, "unknown" unless KINDS.include?(@name)

      @kit.with_lock do
        raise Refused, "closed" unless @kit.open?

        @state = Stage.of(@kit)
        raise Stale unless FREE.include?(@name) || Integer(@params[:rev], exception: false) == @state["rev"]

        before = @state.deep_dup
        send(@name)
        save(before)
      end
      @kit.announce
      @kit
    end

    private

    def save(before)
      history = @kit.history
      unless FREE.include?(@name)
        history = [before, *history].first(HISTORY) unless @name == "undo"
        history = history.drop(1) if @name == "undo"
        @state.merge!("rev" => before["rev"] + 1, "by" => @by&.name, "at" => now)
      end
      @kit.update!(state: @state, history: history, version: @kit.version + 1)
    end

    def now = StreamKit.ms(Time.current)

    def facts = @facts ||= Source.for(@kit)

    # On stream: OBS goes there, even when it already was the screen (someone may have changed the scene by hand).
    def go(screen)
      @state["screen"] = screen
      @state["seq"] += 1
    end

    def show
      screen = @params[:screen].to_s
      raise Refused, "screen" unless (Scenes::SCREENS - %w[cameras]).include?(screen)

      ready!(screen)
      go(screen)
    end

    # A screen with nothing to show never goes on stream.
    def ready!(screen) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
      case screen
      when "table" then @state["table"] || raise(Refused, "no_table")
      when "player", "road"
        @state["player_id"] ||= first_player || raise(Refused, "no_player")
        raise Refused, "private" if screen == "road" && private?(@state["player_id"])
      when "standings" then raise Refused, "no_standings" if facts[:order].empty?
      when "cut" then raise Refused, "no_cut" if facts[:rounds].none? { |round| round[:kind] == "cut" }
      when "champion" then raise Refused, "no_champion" unless Champion.of(facts)
      end
    end

    # Its rounds and results never go on stream.
    def private?(id) = facts[:people].dig(id, :private)

    def first_player = @state.dig("table", "seats")&.first

    # A table of the round being played goes on stream. The same table again keeps its life totals; another one starts
    # with life off and everyone at 40.
    def take # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
      round = facts[:rounds].last or raise Refused, "no_round"
      # Table 2 of the round the dock was showing, never the same number of one that came out meanwhile.
      raise Refused, "round_out" if @params[:round_id].present? && @params[:round_id] != round[:id]

      number = Integer(@params[:number], exception: false)
      table = round[:tables].find { |candidate| candidate[:number] == number } or raise Refused, "no_table"
      same = @state["table"] && @state["table"]["round_id"] == round[:id] && @state["table"]["number"] == number &&
             @state["table"]["seats"].sort == table[:seats].sort
      @state["table"] = { "round_id" => round[:id], "number" => number, "seats" => table[:seats] }
      new_table(table) unless same
      go("table")
    end

    def new_table(table)
      @state.merge!("life" => table[:seats].index_with { Stage::LIFE }, "life_on" => false,
                    "player_id" => table[:seats].first)
    end

    def layout
      layout = @params[:layout].to_s
      raise Refused, "layout" unless Scenes::LAYOUTS.include?(layout)

      @state["layout"] = layout
      go("table") if @state["screen"] == "table"
    end

    # by: a step, or to: a number typed. Only for who sits at the table on stream.
    def life
      id = @params[:id].to_s
      raise Refused, "life" unless @state["life"].key?(id)

      step = Integer(@params[:by], exception: false)
      total = step ? @state["life"][id] + step : Integer(@params[:to], exception: false)
      raise Refused, "life" unless total

      @state["life"][id] = total.clamp(LIFE_RANGE)
    end

    def life_on = @state["life_on"] = on?

    def rotate = @state["rotate"] = (@state["rotate"] + 1) % 4

    def player
      id = @params[:id].to_s
      raise Refused, "no_player" unless facts[:people].key?(id)
      raise Refused, "private" if @params[:screen] == "road" && private?(id)

      @state["player_id"] = id
      go(@params[:screen] == "road" ? "road" : "player") if @params[:screen].present?
    end

    # which: starting or break; minutes sets it from now, add moves it, stop holds it where it is.
    def countdown # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/MethodLength, Metrics/PerceivedComplexity -- the buttons of one clock
      which = @params[:which].to_s
      raise Refused, "countdown" unless %w[starting break].include?(which)

      left = left_of(@state[which])
      if (minutes = Integer(@params[:minutes], exception: false))
        @state[which] = { "ends_at" => now + (minutes.clamp(1, COUNTDOWN_MAX) * 60_000) }
      elsif (add = Integer(@params[:add], exception: false))
        return if left.nil? && add.negative? # nothing set yet to take from

        moved = (left.to_i + (add * 60_000)).clamp(0, COUNTDOWN_MAX * 60_000)
        @state[which] = @state[which]["left"] ? { "left" => moved } : { "ends_at" => now + moved }
      elsif @params[:stop]
        @state[which] = left.to_i.positive? ? { "left" => left } : {}
      elsif @params[:start]
        @state[which] = { "ends_at" => now + left.to_i }
      end
    end

    def left_of(clock) = clock["left"] || (clock["ends_at"] && [clock["ends_at"] - now, 0].max)

    def casters # rubocop:disable Metrics/AbcSize
      rows =
        Array(@params[:casters]).first(3).map do |row|
          row = row.to_h.with_indifferent_access
          { "name" => row[:name].to_s.squish.first(40), "handle" => row[:handle].to_s.squish.first(40),
            "source" => row[:source] == "remote" ? "remote" : "camera" }
        end
      rows = rows.presence || Stage::CASTERS
      # One, two and three casters are different scenes in OBS.
      go("casters") if @state["screen"] == "casters" && rows.size != @state["casters"].size
      @state["casters"] = rows
    end

    def names = @state["names_until"] = now + NAMES_FOR.in_milliseconds

    # What a player's name, flag or commander reads on this stream only; blank goes back to the site's.
    def edit # rubocop:disable Metrics/AbcSize
      id = @params[:id].to_s
      raise Refused, "no_player" unless facts[:people].key?(id)

      row = EDIT_LIMITS.to_h { |field, max| [field, @params[field].to_s.squish.first(max).presence] }
      row["country"] = row["country"]&.upcase
      row["country"] = nil unless Event.country_codes.include?(row["country"])
      row.compact!
      row.empty? ? @state["edits"].delete(id) : @state["edits"][id] = row
    end

    # Cameras only, and back to what was there.
    def hide
      if on?
        @state["before"] = @state["screen"] unless @state["screen"] == "cameras"
        go("cameras")
      else
        go(@state["before"].presence || "starting")
        @state["before"] = nil
      end
    end

    # As it was before the last press. The life totals of the same table stay as they are now.
    def undo
      last = @kit.history.first or raise Refused, "nothing"
      kept = @state.slice("rev", "seq")
      kept["life"] = @state["life"] if last["table"] == @state["table"]
      @state = Stage::DEFAULTS.merge(last).merge(kept)
      go(@state["screen"])
    end

    def on? = ActiveModel::Type::Boolean.new.cast(@params[:on]) == true
  end
end
