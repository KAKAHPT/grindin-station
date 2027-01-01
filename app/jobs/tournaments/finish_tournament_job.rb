# frozen_string_literal: true

module Tournaments
  class FinishTournamentJob < ApplicationJob
    def perform(tournament)
      record_final_positions(tournament)
      post_result(tournament)
      if tournament.circuit.present?
        Circuits::UpdateStandingsJob.perform_now(tournament.circuit, tournament)
      end
      Rankings::RebuildJob.schedule!
      Road::Due.start(tournament)
      StreamKit.event_changed(tournament.id)
    end

    private

    # The feed's result post, one per event, right again when the winner changes: "<winner> won <event> (<n> players)",
    # signed by the organizer. A name with a word the feed refuses (Post) keeps it off the feed; the event still ends.
    def post_result(tournament) # rubocop:disable Metrics/AbcSize
      winner = tournament.event_participants.find_by(final_position: 1)
      author = tournament.event_organizer&.user
      return unless winner && author && !tournament.unlisted

      players = tournament.event_participants.where.not(final_position: nil).count
      post = Post.find_or_initialize_by(event: tournament, kind: "result") { |fresh| fresh.user = author }
      post.body = I18n.t("feed.result_body", winner: winner.real_name, event: tournament.name, count: players)
      post.save || (post.persisted? && post.destroy!)
    end

    # Every non-waitlisted participant who played gets a unique position 1..N: playing players before dropped ones (a
    # player seated in the cut keeps their place there, whatever they press afterwards), who reached the cut before who
    # did not (a swiss result corrected later puts nobody between the finalists), each group by rank_score, which puts
    # top-cut advancements first (the cut winner, then the finalists, then earlier eliminations) and then the swiss
    # order. Waitlisted players and those who dropped before finishing a round get nil; finishing again recomputes.
    def record_final_positions(tournament)
      positions = Arel::Nodes::Case.new(EventParticipant.arel_table[:id])
      ranked = final_order(tournament)
      ranked.each.with_index(1) { |participant, position| positions.when(participant.id).then(position) }

      # The new time tells the site's Metagame page to read this tournament again (Metagame::Site#summary).
      tournament.transaction do
        tournament.event_participants.update_all(final_position: ranked.empty? ? nil : positions, # rubocop:disable Rails/SkipsModelValidations
                                                 updated_at: Time.current)
      end
    end

    def final_order(tournament)
      EventParticipant.standings_for(tournament).select(&:ranked?)
        .sort_by do |participant|
          group = [participant.left_the_ranking? ? 1 : 0, participant.reached_cut? ? 0 : 1]
          [*group, -participant.rank_score, participant.id]
        end
    end
  end
end
