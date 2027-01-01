# frozen_string_literal: true

module Rankings
  # How many places each line of a leaderboard moved with the latest event it counts: the list as it was without that
  # event beside the list as it is. { player id or team => places }, up is positive; a line that was on no list is left
  # out.
  class Moves
    def self.call(...) = new(...).call

    # kind: a Board table (:points, :elo, :teams_board); rows: its rows, in order.
    def initialize(board, kind, rows)
      @board = board
      @kind = kind
      @rows = rows
    end

    def call
      places = before.each_with_index.to_h
      @rows.map { |row| key(row) }.each_with_index
        .filter_map { |id, index| [id, places[id] - index] if places[id] }.to_h
    end

    private

    def key(row) = @kind == :teams_board ? row.team : row.player.id

    def before
      return [] if @rows.empty?
      return @board.teams_before if @kind == :teams_board

      names = @rows.to_h { |row| [row.player.id, row.player.name] }
      @kind == :elo ? @board.elo_before(names) : @board.points_before(names)
    end
  end
end
