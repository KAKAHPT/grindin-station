# frozen_string_literal: true

module Euro
  module Events
    # Whoever holds a request returns it to the TO who submitted it, with a written reason; they may answer and
    # send it again, or withdraw it.
    class SendBack < Step
      FROM = %w[with_country with_final].freeze
      KIND = "sent_back"
      REASON = true
      NOTICE = "euro_event_sent_back"

      private

      def allowed? = holder?
      def needs_tournament? = false
      def apply = move("sent_back")
    end
  end
end
