# frozen_string_literal: true

module StreamKit
  # Everything the dock shows, for who is signed in to it. phase: "events" (choose one) or "event" (one is open).
  class DockState
    def initialize(dock)
      @dock = dock
      @user = dock.user
      @access = OpenEvent.new(@user)
    end

    def to_h
      kit = @dock.kit
      role = @access.role_in(kit)
      base = { user: { name: @user.display_name }, now: StreamKit.ms(Time.current) }
      if role
        base.merge(phase: "event", events: events,
                   **event(kit, role))
      else
        base.merge(phase: "events", events: events, **choice)
      end
    end

    private

    # first: the person's own kit was never set up; none: nobody gave this account the kit.
    def choice
      own = @access.own_kit
      { own: own.present?, first: own.present? && !own.brands.exists?(event_id: nil),
        none: own.nil? && events.empty?, brand: (general_brand(own) if own) }
    end

    def general_brand(kit) = LiveState.new(kit, facts: Practice::NOTHING, look: kit.brand_for(nil)).brand

    def events
      @events ||=
        begin
          rows = @access.rows
          Event.load_players_counts(rows.map(&:event))
          rounds = Round.where(event: rows.map(&:event), published: true).group(:event_id).maximum(:number)
          rows.map { |row| event_row(row, rounds[row.event.id]) }
        end
    end

    def event_row(row, round) # rubocop:disable Metrics/AbcSize
      event = row.event
      { id: event.id, name: event.name, players: event.players_count, state: event.state, role: row.role,
        when: (event.start_time.iso8601 unless event.date_tba), round: round, logo: logo(row.kit),
        open: row.kit.event_id == event.id && row.kit.obs_on?, kit: row.kit.id, mine: mine?(row.kit) }
    end

    # The kit's own person, who changes the brand of every event and its sponsors.
    def mine?(kit) = kit.event_organizer.user_id == @user.id

    def logo(kit)
      picture = (@logos ||= {})[kit.id] ||= kit.brand_for(nil).logo || :none
      Rails.application.routes.url_helpers.rails_representation_path(picture, only_path: true) unless picture == :none
    end

    def event(kit, role) # rubocop:disable Metrics/AbcSize
      live = LiveState.new(kit)
      { kit: kit_facts(kit), event_id: kit.event_id || OpenEvent::PRACTICE,
        event_name: (kit.event.name unless kit.practice?), own: @access.own_kit.present?,
        practice: kit.practice?, can_brand: role == "organizer",
        mine: mine?(kit), ticket: kit.ticket,
        live: live.to_h, look: look(live.look), state: live.state, can_undo: kit.history.any?,
        alerts: alerts(live), round: round(live.facts), players: players(live), hidden: live.facts[:hidden],
        ready: ready(live), caster_links: caster_links(kit) }
    end

    # What a caster at home opens to send camera and voice.
    def caster_links(kit) = (1..Scenes::CASTERS.size).map { |number| CasterLink.new(kit, number).send_url }

    def kit_facts(kit)
      { id: kit.id, name: kit.name, obs: { on: kit.obs_on?, level: kit.obs["level"], version: kit.obs["version"],
                                           scene: kit.obs["scene"], ever: kit.obs_seen_at.present? } }
    end

    def look(look)
      Brand::SWITCHES.index_with { |name| look.show?(name.to_s.delete_prefix("show_")) }.merge(readable: look.readable?)
    end

    # What someone should look at: a newer round is out, the seats changed, the round on stream is gone.
    def alerts(live) # rubocop:disable Metrics/AbcSize
      return [] unless live.state["table"]

      latest = live.facts[:rounds].last
      on_air = live.site_table
      return ["round_gone"] if on_air.nil?
      return ["new_round"] if latest[:id] != live.state["table"]["round_id"]

      on_air[:seats].sort == live.state["table"]["seats"].sort ? [] : ["seats_changed"]
    end

    # The tables of the latest round, to choose from.
    def round(facts)
      latest = facts[:rounds].last or return
      latest.slice(:id, :number, :kind, :size, :final, :finished).merge(
        tables: latest[:tables].map { |table| table.slice(:number, :status, :seats, :winner) }
      )
    end

    def players(live) # rubocop:disable Metrics/AbcSize
      live.facts[:people].map do |id, row|
        edit = live.state["edits"][id].to_h
        { id: id, name: edit["name"] || row[:name], country: edit["country"] || row[:country],
          commander: edit["commander"] || row[:commander], rank: row[:rank], points: row[:points],
          private: row[:private] || false,
          edited: edit.any?, site: row.slice(:name, :country, :commander) }
      end
    end

    # Screens that have something to show.
    def ready(live) # rubocop:disable Metrics/AbcSize
      chosen = live.state["player_id"]
      { table: live.state["table"].present?, player: live.facts[:people].any?,
        road: live.facts[:people].any? && !live.private?(chosen), standings: live.facts[:order].any?,
        cut: live.facts[:rounds].any? { |row| row[:kind] == "cut" }, champion: Champion.of(live.facts).present? }
    end
  end
end
