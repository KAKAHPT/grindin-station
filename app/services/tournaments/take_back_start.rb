# frozen_string_literal: true

module Tournaments
  # Round 1 undone (Round#undo!): the tournament is as it was before the start, with registration closed. Whoever was
  # missing is added and it starts again. What the start did by itself goes back: the players it left out without
  # check-in are in again, and the rounds and the cut it worked out follow the number of players again. The seed stays,
  # so the same players are drawn the same way: undoing is no second draw.
  module TakeBackStart
    extend self

    # Inside Round#undo!, which holds the event. round: the round 1 that is gone.
    def call(event, round)
      from = event.state
      start = last_start(event)
      # The state machine has no way back on purpose: this is the only one. Nothing it would start applies.
      event.update_columns(state: Tournament.states[:registration_closed], updated_at: Time.current, # rubocop:disable Rails/SkipsModelValidations
                           **worked_out(start))
      bring_back(event, start)
      event.fill_from_waitlist!
      ::Standings::Snapshot.discard(event, round.number)
      forget_notices(round)
      Audit.record(:event_state_changed, subject: event, event: event, from: from, to: "registration_closed")
      ActiveRecord.after_all_transactions_commit { refresh_pages(event.id) }
    end

    private

    # Written by Organizer::TournamentsController with what the start did by itself (Tournament#start_marks).
    def last_start(event)
      AuditEvent.where(event: event, action: "event_state_changed")
        .where("data ->> 'from' = 'registration_closed' AND data ->> 'to' IN ('swiss', 'single_elimination')")
        .order(:created_at).last
    end

    def worked_out(start)
      (Array(start&.data&.dig("worked_out")) & %w[swiss_rounds_count top_cut_size]).to_h { |name| [name.to_sym, nil] }
    end

    # Not who was brought back and then marked by the desk: that is the desk's own word.
    def bring_back(event, start)
      return unless start

      event.event_participants.where(id: left_out(event, start), dropped: true, drop_reason: "no_show")
        .where(dropped_at: ..start.created_at)
        .update_all(dropped: false, dropped_at: nil, drop_reason: nil, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    end

    # A start from before the log kept this list wrote a row for each player it left out, in the same request.
    def left_out(event, start)
      start.data.fetch("left_out") do
        next [] if start.request_id.blank?

        AuditEvent.where(event: event, action: "participant_dropped", request_id: start.request_id).pluck(:subject_id)
      end
    end

    # "Round 1 is out, your table is 3" is no longer true; the next one says it again.
    def forget_notices(round)
      notices = Notification.where(kind: "round_published", subject_type: "Round", subject_id: round.id)
      users = notices.pluck(:user_id)
      notices.delete_all
      return if users.empty?

      ActiveRecord.after_all_transactions_commit { Notifications::BroadcastCountJob.perform_later(users) }
    end

    # There is no round to speak for them (Live::BroadcastRoundJob).
    def refresh_pages(event_id)
      LiveBroadcasts.refresh_pairings(event_id)
      LiveBroadcasts.refresh_standings(event_id)
      LiveBroadcasts.refresh_rounds(event_id)
      LiveBroadcasts.refresh_judge_center(event_id)
      StreamKit.event_changed(event_id)
    end
  end
end
