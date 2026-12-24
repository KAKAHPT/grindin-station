# frozen_string_literal: true

module NoInternet
  # One round of KeepAsPlayed, written as it was on the computer. The tables that are the same stay (with their judge
  # calls, penalties and notes); of a result that changes, the old one is kept behind the new one.
  class PlayedRound
    def initialize(event, played, by:, hours:)
      @event = event
      @played = played
      @by = by
      @hours = hours
    end

    # Straight into the tables: a round made by its model would pair itself, publish and tell everybody.
    def write
      @round = @event.rounds.find_by(number: @played["number"]) || insert_round
      tables
      results
      @round.update_columns(**stage, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      return unless @round.past? && @round.is_a?(SwissRound)

      ::Standings::Snapshot.call(Tournament.find(@event.id), @round)
    end

    private

    def stage
      number = @played["number"]
      { published: @played["published"], started_at: (@hours.started(number) if @played["started"]),
        finished_at: (@hours.closed(number) if @played["closed"]) }
    end

    def insert_round
      row = { event_id: @event.id, number: @played["number"], type: @played["type"] }
      Round.find(insert(Round, [row]).first)
    end

    def insert(model, rows)
      model.insert_all!(rows, returning: :id).rows.flatten # rubocop:disable Rails/SkipsModelValidations
    end

    def tables # rubocop:disable Metrics/AbcSize
      wanted = @played["tables"].index_by { |table| table["number"] }
      here = @round.pods.preload(:seatings).to_a
      same, other = here.partition { |pod| same?(pod, wanted[pod.number]) }
      other.each(&:destroy!)
      same.each { |pod| clear(pod) }
      new_tables(wanted.except(*same.map(&:number)).values)
    end

    def same?(pod, table)
      return false unless table && pod.size == table["size"]

      seats = pod.seatings.map { |seat| [seat.order, seat.event_participant_id] }
      seats.sort == table["seats"].each.with_index(1).map { |player, seat| [seat, player] }
    end

    # What phones left waiting there no longer counts.
    def clear(pod)
      pod.update_columns(pending_result: nil, confirmations: {}, disputed: false, review_requested_at: nil) # rubocop:disable Rails/SkipsModelValidations
    end

    def new_tables(tables)
      return if tables.empty?

      ids = insert(Pod, tables.map { |table| { round_id: @round.id, number: table["number"], size: table["size"] } })
      insert(Seating, ids.zip(tables).flat_map { |pod_id, table| new_seats(pod_id, table["seats"]) })
    end

    def new_seats(pod_id, players)
      players.map.with_index(1) do |player, seat|
        { pod_id: pod_id, event_participant_id: player, order: seat, assigned_by: "manual" }
      end
    end

    def results # rubocop:disable Metrics/AbcSize
      here = Result.current.where(round_id: @round.id).index_by(&:event_participant_id)
      wanted = @played["results"]
      # With the ones it had replaced, which would count again on their own.
      Result.where(round_id: @round.id, event_participant_id: here.keys - wanted.keys).delete_all
      changed = wanted.reject { |player, type| here[player]&.type == type }
      return if changed.empty?

      # The old row points at the new one first: the database checks that at the end (Results::Apply#supersede).
      rows = changed.map { |player, type| new_result(player, type) }
      # Its updated_at is when it was replaced (Results::LiftPenalty reads it).
      replaced = { updated_at: Time.current }
      rows.each { |row| here[row[:event_participant_id]]&.update_columns(superseded_by_id: row[:id], **replaced) } # rubocop:disable Rails/SkipsModelValidations
      insert(Result, rows)
    end

    def new_result(player, type)
      { id: SecureRandom.uuid, round_id: @round.id, event_participant_id: player, type: type,
        recorded_by_user_id: @by&.id }
    end
  end
end
