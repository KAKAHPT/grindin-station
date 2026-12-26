# frozen_string_literal: true

module ApiKeys
  # An organizer's request for a key of the API (owner, 2026-12-26), only while the admins let them ask on the site
  # (Admin → API): one at a time, told to the site admins under the bell and on the Overview. Giving access answers it;
  # a no too, and then it may be asked again WAIT days later. As StreamKit::Request.
  class Request
    WAIT = 30
    TEXT_MAX = 500
    SWITCH = "api_ask_on_site"

    def self.open? = SiteSetting.on?(SWITCH)

    def self.waiting
      EventOrganizer.joins(:user).where.not(api_asked_at: nil)
        .where(suspended_at: nil, users: { anonymized_at: nil }).order(:api_asked_at)
    end

    def initialize(organizer)
      @organizer = organizer
    end

    def waiting? = asked_at.present?

    def asked_at = @organizer.api_asked_at

    # The day a declined organizer may ask again (nil: now).
    def allowed_on
      day = @organizer.api_declined_at&.to_date&.+(WAIT)
      day if day&.future?
    end

    # What is wrong with what was written (:site, :text), empty when it may be sent.
    def self.problems(site:, text:)
      { site: !(site && site.length <= ApiKey::SITE_MAX && ApiKey.site?(site)),
        text: text.blank? || text.length > TEXT_MAX }.select { |_, wrong| wrong }.keys
    end

    # false: nothing to ask (a key already, a request waits, declined a short time ago, or the switch went off).
    def ask!(site:, text:)
      asked =
        @organizer.with_lock do
          next false if waiting? || allowed_on || @organizer.api_key&.usable? || !self.class.open?

          @organizer.update!(api_asked_at: Time.current, api_declined_at: nil, api_ask_site: site, api_ask_text: text)
        end
      tell_admins if asked
      asked
    end

    # Give access, pressed on a request: nil when it was answered meanwhile or its organizer is gone.
    def answer!(by:)
      @organizer.with_lock { give!(by: by) if waiting? && @organizer.reachable? }
    end

    # The organizer may make their key now. nil: they have one that works.
    def give!(by:, site: nil, ends_on: nil)
      key = ApiKey.give!(@organizer, by: by, site: site || @organizer.api_ask_site, ends_on: ends_on)
      close!
      return unless key

      Audit.record("api_given", subject: @organizer, organizer: @organizer.name, ends_on: ends_on)
      tell("api_given")
      key
    end

    # false: it was answered meanwhile.
    def decline!
      declined = @organizer.with_lock { waiting? && @organizer.update!(**NOTHING, api_declined_at: Time.current) }
      if declined
        Audit.record("api_declined", subject: @organizer, organizer: @organizer.name)
        tell("api_declined")
      end
      declined
    end

    NOTHING = { api_asked_at: nil, api_ask_site: nil, api_ask_text: nil }.freeze

    def close! = @organizer.with_lock { @organizer.update!(**NOTHING, api_declined_at: nil) }

    private

    def tell(kind) = Notify.create_for([@organizer.user_id], kind: kind, subject: @organizer)

    def tell_admins
      Audit.record("api_asked", subject: @organizer, organizer: @organizer.name)
      Notify.create_for(User.where(admin: true).ids, kind: "api_asked", subject: @organizer)
    end
  end
end
