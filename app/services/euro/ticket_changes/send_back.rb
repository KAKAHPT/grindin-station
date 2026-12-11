# frozen_string_literal: true

module Euro
  module TicketChanges
    # The country TO sends a regional TO's request back, with a reason. It ends there; the TO may ask again.
    class SendBack < Step
      FROM = %w[with_country].freeze
      KIND = "sent_back"
      REASON = true
      NOTICE = "euro_change_sent_back"

      private

      def allowed? = holder?
      def apply = move("sent_back", decided_by: by.user)
    end
  end
end
