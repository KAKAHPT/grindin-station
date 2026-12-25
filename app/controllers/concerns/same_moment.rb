# frozen_string_literal: true

# Two people acting on the same league table in the same instant: the database lets one through, and the other looks at
# the page again with "try again" (it was an error page). A row refused for a reason of its own says the reason. The
# controller says which page: #page_again.
module SameMoment
  extend ActiveSupport::Concern

  included do
    rescue_from ActiveRecord::RecordNotUnique, ActiveRecord::Deadlocked, ActiveRecord::RecordInvalid do |error|
      Rails.error.report(error, handled: true)
      refused = error.record if error.is_a?(ActiveRecord::RecordInvalid)
      reason = refused.errors.full_messages.to_sentence if refused
      redirect_to page_again, alert: reason.presence || t("flash.alert.try_again_later")
    end
  end
end
