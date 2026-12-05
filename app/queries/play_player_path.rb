# frozen_string_literal: true

# One participant's path through an event: a step per closed round they were in, with the table, the seat,
# their result and who sat with them; in a tournament also the published round being played (Playing). Read by the
# standings' player dialog (Play::StandingsController#player) and the leagues' paths.
class PlayPlayerPath
  Step = Data.define(:round, :pod, :seat, :result, :others, :winner)
  # Tone of each outcome (status_chip and the timeline dot): green won, yellow drew, red lost.
  TONES = { "win" => :ok, "advance" => :ok, "winner" => :ok, "draw" => :warn, "bye" => :ink, "playing" => :ink,
            "loss" => :danger, "eliminated" => :danger, "penalty" => :danger, "none" => :muted }.freeze

  def self.call(event, participant) = new(event, participant).steps

  def initialize(event, participant)
    @event = event
    @participant = participant
  end

  def steps
    rounds.filter_map do |round|
      pod = round.pods.find { |p| p.seatings.any? { |s| s.event_participant_id == @participant.id } }
      result = round.results.find { |r| r.event_participant_id == @participant.id }
      step(round, pod, result) if played?(pod, result)
    end
  end

  private

  def rounds
    scope = @event.rounds.finished
    scope = scope.or(@event.rounds.published.where(finished_at: nil)) if @event.is_a?(Tournament)
    scope.order(:number)
      .preload(:results, pods: { seatings: { event_participant: { player: :user } } }).to_a
  end

  # A table or a result, except the Eliminated with no table that missing the cut leaves in the first cut round:
  # not a game, so no step (it would read as a bye).
  def played?(pod, result)
    return true if pod

    result.present? && !result.is_a?(Eliminated)
  end

  def step(round, pod, result)
    seatings = pod ? pod.seatings.sort_by(&:order) : []
    mine = seatings.find { |s| s.event_participant_id == @participant.id }
    Step.new(round: round, pod: pod, seat: mine&.order, result: outcome(result, pod, round),
             others: seatings - [mine], winner: winner_id(round, seatings))
  end

  # The participant who won (or advanced from) the table, if any.
  def winner_id(round, seatings)
    seated = seatings.map(&:event_participant_id)
    won = round.results.find { |r| r.class.in?([Win, Advance]) && seated.include?(r.event_participant_id) }
    won&.event_participant_id
  end

  # win, loss, draw, penalty, advance, winner (advancing from the final), eliminated, bye (a result with no
  # table), playing (the round is still being played) or none (no result recorded).
  def outcome(result, pod, round)
    return "playing" if result.nil? && round.finished_at.nil?
    return "none" unless result
    return "bye" if pod.nil?
    return "winner" if result.is_a?(Advance) && round.last_single_elimination_round?

    result.type.downcase
  end
end
