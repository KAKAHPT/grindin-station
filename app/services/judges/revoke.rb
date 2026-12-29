# frozen_string_literal: true

module Judges
  # A site admin takes the Judge badge back: the user's judge answers are cleared and every approved request of theirs
  # (a judge's later request for a new level is approved beside the first) is stamped revoked, so none is left to
  # revoke twice (the requests and their judging history stay). Staff rows stay too, the organizer decides; the
  # organizers of events not yet started where the person is a judge get a bell notice. Returns true, or :not_approved.
  class Revoke
    CLEARED = { judge_since: nil, judge_kind: nil, judge_programme: nil, judge_level: nil, judge_country: nil,
                judge_languages: nil, judge_verified_at: nil, judge_public: false,
                judge_first: false }.freeze
    NOT_STARTED = %w[draft registration_open registration_closed].freeze

    def self.call(request, by:) # rubocop:disable Metrics/MethodLength -- the locked decision, then its notices
      user = request.user
      revoked =
        request.with_lock do
          next :not_approved unless request.approved?

          user.judge_requests.approved.update_all(revoked_at: Time.current, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations -- timestamps only
          user.update!(CLEARED)
          true
        end
      return revoked unless revoked == true

      Audit.record("judge_revoked", actor: by, subject: request)
      Notify.create_for([user.id], kind: "judge_revoked", subject: request)
      tell_organizers(user)
      true
    end

    def self.tell_organizers(user)
      user.event_staff.judges.includes(event: :event_organizer).find_each do |staff|
        event = staff.event
        next unless NOT_STARTED.include?(event.state)

        Notify.create_for([event.event_organizer&.user_id], kind: "judge_staff_revoked", subject: staff)
      end
    end
    private_class_method :tell_organizers
  end
end
