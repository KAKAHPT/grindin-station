# frozen_string_literal: true

module Scoring
  # A league's standings by wager. Everyone starts with the league's starting_points; at each game every
  # player stakes wager_percentage % of the points they hold at that moment. A single winner takes the pot.
  # When everyone draws, the league's draw_rule decides: "split" shares the pot equally, "lost" gives it to
  # nobody. A player with a match loss loses their stake whatever the table says: a shared pot goes to the others
  # (owner, 2026-12-25). Points are whole numbers: a stake is rounded to the point and a shared pot is divided without
  # fractions (what does not divide, at most three points, is not handed out). The games are replayed in the
  # order they ended, from scratch, after every final result,
  # correction or cancelled table.
  class PointWager
    def initialize(event)
      @event = event
      @percent = (event.wager_percentage || 0).to_d
    end

    def recalculate_all!
      participants = @event.event_participants.to_a
      scores = participants.to_h { |participant| [participant.id, @event.starting_points.to_d] }
      settled_pods.each { |pod, results| play(pod, results, scores) }
      participants.each do |participant|
        score = scores.fetch(participant.id).round
        next if participant.league_score == score

        participant.update_columns(league_score: score, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      end
    end

    # What one settled game did to each of its players' scores ({ participant_id => +/- points }), replayed in the
    # same order as recalculate_all!; nil while the game is not settled. Read by the Discord table message.
    def changes_for(target) = game_for(target)&.fetch(:changes)

    # One settled game: { changes: { participant_id => +/- points }, scores: { participant_id => score after it } };
    # nil while it is not settled. Read by the Discord result picture.
    def game_for(target)
      scores = starting_scores
      settled_pods.each do |pod, results|
        before = scores.slice(*results.keys)
        play(pod, results, scores)
        next unless pod.id == target.id

        return { changes: results.keys.index_with { |id| (scores.fetch(id) - before.fetch(id)).round },
                 scores: results.keys.index_with { |id| scores.fetch(id).round } }
      end
      nil
    end

    # One player's score from the start and after each of their settled games, in order (the /me picture's line).
    def history_for(participant)
      scores = starting_scores
      line = [scores.fetch(participant.id).round]
      settled_pods.each do |pod, results|
        play(pod, results, scores)
        line << scores.fetch(participant.id).round if results.key?(participant.id)
      end
      line
    end

    # [pod, { participant id => current result }] of every league game with a result for each seat, in the
    # order the games ended. Read by the public league feed (Feeds::LeagueLive).
    def settled_pods
      rounds = @event.rounds.play_rounds.includes(:results, pods: :seatings)
        .order(Arel.sql("COALESCE(rounds.finished_at, rounds.created_at)"), :number)
      rounds.flat_map do |round|
        results = round.results.index_by(&:event_participant_id)
        round.pods.filter_map do |pod|
          seated = pod.seatings.map(&:event_participant_id)
          [pod, results.slice(*seated)] if seated.any? && seated.all? { |id| results.key?(id) }
        end
      end
    end

    private

    def starting_scores = @event.event_participants.pluck(:id).index_with { @event.starting_points.to_d }

    def play(_pod, results, scores)
      stakes = results.keys.index_with { |id| (scores.fetch(id) * @percent / 100).round }
      winners = results.select { |_, result| result.is_a?(Win) }.keys
      stakes.each { |id, stake| scores[id] -= stake }
      pot = stakes.values.sum

      if winners.one? then scores[winners.first] += pot
      elsif @event.draw_rule == "split" then share(pot, results, scores)
      end
    end

    def share(pot, results, scores)
      sharing = results.reject { |_, result| result.is_a?(Penalty) }.keys
      sharing.each { |id| scores[id] += pot.div(sharing.size) }
    end
  end
end
