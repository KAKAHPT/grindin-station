# frozen_string_literal: true

module Results
  # A match loss or disqualification taken back after the round closed: the player's seat takes what the table says now,
  # written as any other correction, so what was there before stays as history. The other seats are not touched.
  class LiftPenalty < Apply
    DECIDING = %w[Win Advance Draw].freeze
    LOSSES = %w[Loss Eliminated].freeze

    def self.call(pod:, participant:) = new(pod: pod, participant: participant).call

    # Whether the table says what the seat takes: somebody won, they drew, or the others all lost and the win was here.
    def self.told?(pod:, participant:) = new(pod: pod, participant: participant).told?

    def initialize(pod:, participant:)
      super(pod: pod, type: "Penalty", winner: participant, by: nil)
      @type, @score = verdict
    end

    def told? = rivals.any? { |row| deciding?(row) } || everyone_else_lost?

    private

    # It is the one taken back.
    def penalty_stands! = nil

    def assignments = { @winner => @type }

    # [the seat's result, its games]. The other seats' results come first: one of them won, they drew, or they all lost
    # and the win was here. Only when they do not tell (another player is penalised too) what was replaced does.
    def verdict
      told = rivals.find { |row| deciding?(row) }
      return from(told) if told
      return [win, mirrored(rivals.first)] if everyone_else_lost?

      told = last_replaced
      told ? from(told) : [loss, own_loss_games]
    end

    # A replaced row is not written again, so updated_at is when it was replaced. A draw from before the table was given
    # to somebody (a seat lost since) does not come back.
    def last_replaced
      row = replaced.select { |old| deciding?(old) }.max_by(&:updated_at)
      row unless row&.type == "Draw" && rivals.any? { |rival| lost?(rival) }
    end

    def own_loss_games
      replaced.select { |row| own?(row) && lost?(row) }.max_by(&:updated_at)&.games || [0, 0, 0]
    end

    def from(row)
      return [row.type, row.games] if own?(row)

      [row.type == "Draw" ? "Draw" : loss, mirrored(row)]
    end

    # The table's results: [replaced, current].
    def rows
      @rows ||= Result.where(round: @round, event_participant_id: @pod.seatings.map(&:event_participant_id))
        .partition(&:superseded_by_id)
    end

    def replaced = rows.first
    def rivals = rows.last.reject { |row| own?(row) }
    def everyone_else_lost? = rivals.size == @pod.seatings.size - 1 && rivals.all? { |row| lost?(row) }
    def deciding?(row) = DECIDING.include?(row.type)
    def lost?(row) = LOSSES.include?(row.type)
    def own?(row) = row.event_participant_id == @winner.id

    # A 1v1 score seen from the other seat; 0-0-0 in pods.
    def mirrored(row) = row ? row.games.values_at(1, 0, 2) : [0, 0, 0]

    def cut? = @round.is_a?(SingleEliminationRound)
    def win = cut? ? "Advance" : "Win"
    def loss = cut? ? "Eliminated" : "Loss"
  end
end
