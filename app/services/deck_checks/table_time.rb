# frozen_string_literal: true

module DeckChecks
  # The time a deck check took from its table, given back as extra time: whether there is a clock to add it to, how many
  # minutes come on top of the check's length and what earlier checks of this table gave already.
  class TableTime
    def initialize(pod)
      @pod = pod
    end

    # A round that is out (its clock may not run yet), still open and with a time limit, and a table with no result.
    def offered?
      return false if @pod.nil?

      round = @pod.round
      round.published? && !round.past? && round.duration.present? && !@pod.finished?
    end

    def extra = EXTRA.fetch(@pod.round.event.format.to_sym)
    def given = DeckCheck.where(pod: @pod).sum(:time_given)
  end
end
