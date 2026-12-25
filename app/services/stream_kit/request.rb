# frozen_string_literal: true

module StreamKit
  # An organizer's request for the kit (owner, 2026-12-24): one at a time, told to the site admins under the bell and
  # on the Overview. Giving the kit answers it; "not now" too, and then it may be asked again WAIT days later.
  class Request
    WAIT = 30

    def self.waiting
      EventOrganizer.joins(:user).where.not(stream_kit_asked_at: nil)
        .where(suspended_at: nil, users: { anonymized_at: nil })
        .where.not(id: Kit.active.select(:event_organizer_id)).order(:stream_kit_asked_at)
    end

    def initialize(organizer)
      @organizer = organizer
    end

    def waiting? = asked_at.present?

    def asked_at = @organizer.stream_kit_asked_at

    # The day a declined organizer may ask again (nil: now).
    def allowed_on
      day = @organizer.stream_kit_declined_at&.to_date&.+(WAIT)
      day if day&.future?
    end

    # false: nothing to ask (it has the kit, a request waits already, or it was declined a short time ago).
    def ask!
      asked =
        @organizer.with_lock do
          next false if waiting? || allowed_on || Kit.active.exists?(event_organizer: @organizer)

          @organizer.update!(stream_kit_asked_at: Time.current, stream_kit_declined_at: nil)
        end
      tell_admins if asked
      asked
    end

    # false: it was answered meanwhile.
    def decline!
      declined =
        @organizer.with_lock do
          waiting? && @organizer.update!(stream_kit_asked_at: nil, stream_kit_declined_at: Time.current)
        end
      if declined
        Audit.record("stream_kit_declined", subject: @organizer, organizer: @organizer.name)
        tell_declined if Features.on?(:stream_kit_open) # else the page still says it comes soon
      end
      declined
    end

    # The kit was given: nothing waits any more. The lock reads the row again, or a request just sent would stay.
    def close!
      @organizer.with_lock { @organizer.update!(stream_kit_asked_at: nil, stream_kit_declined_at: nil) }
    end

    private

    def tell_declined = Notify.create_for([@organizer.user_id], kind: "stream_kit_declined", subject: @organizer)

    def tell_admins
      Audit.record("stream_kit_asked", subject: @organizer, organizer: @organizer.name)
      Notify.create_for(User.where(admin: true).ids, kind: "stream_kit_asked", subject: @organizer)
    end
  end
end
