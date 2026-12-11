# frozen_string_literal: true

module Euro
  module Events
    # The TO who submitted a request takes it back, while it is not accepted.
    class Withdraw < Step
      FROM = Event::PENDING
      KIND = "withdrawn"

      private

      def allowed? = submitter? || by.site_admin?
      def needs_tournament? = false
      def apply = move("withdrawn")
    end
  end
end
