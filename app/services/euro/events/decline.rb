# frozen_string_literal: true

module Euro
  module Events
    # The Final TO closes a request, with a written reason. The tournament may be submitted again as a new request.
    class Decline < Step
      FROM = %w[with_final].freeze
      KIND = "declined"
      REASON = true
      NOTICE = "euro_event_declined"

      private

      def allowed? = by.final?
      def needs_tournament? = false
      def apply = move("declined", decided_by: by.user)
    end
  end
end
