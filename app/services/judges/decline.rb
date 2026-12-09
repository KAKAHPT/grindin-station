# frozen_string_literal: true

module Judges
  # A site admin declines a Judge badge request with a reason the person sees on their account. A judge whose new
  # request (a new level) is declined keeps the badge they have. Returns true, :not_pending or :reason_needed.
  class Decline
    REASON_LENGTH = 1..300

    def self.call(request, by:, reason:) # rubocop:disable Metrics/MethodLength -- the locked decision, then its notices
      reason = reason.to_s.squish
      return :reason_needed unless REASON_LENGTH.cover?(reason.length)

      declined =
        request.with_lock do
          next :not_pending unless request.pending?

          request.update!(declined_at: Time.current, decline_reason: reason, decided_by: by)
          true
        end
      return declined unless declined == true

      Audit.record("judge_declined", actor: by, subject: request)
      Notify.create_for([request.user_id], kind: "judge_declined", subject: request)
      true
    end
  end
end
