# frozen_string_literal: true

module Judges
  # A site admin approves a Judge badge request (/admin/judges): the answers are copied to the user, who gets a bell
  # notice and an e-mail. A judge's later request (a new level) updates the answers and keeps "judge since".
  # Returns true, or :not_pending when the request was already decided (a second click changes nothing).
  class Approve
    COPIED = { judge_kind: :kind, judge_programme: :programme, judge_level: :level, judge_country: :country,
               judge_languages: :languages }.freeze

    def self.call(request, by:) # rubocop:disable Metrics/MethodLength -- the locked decision, then its notices
      user = request.user
      approved =
        request.with_lock do
          next :not_pending unless request.pending?

          now = Time.current
          request.update!(approved_at: now, decided_by: by)
          user.update!(COPIED.transform_values { |field| request.public_send(field) }
                         .merge(judge_since: user.judge_since || now, judge_verified_at: now))
          true
        end
      return approved unless approved == true

      Audit.record("judge_approved", actor: by, subject: request)
      Notify.create_for([user.id], kind: "judge_approved", subject: request)
      JudgesMailer.approved(user).deliver_later
      true
    end
  end
end
