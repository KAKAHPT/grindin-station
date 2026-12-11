# frozen_string_literal: true

module Events
  # Featured needs a site admin (owner, 2026-12-11). The organizer's tick is a request: it is audited and the site
  # admins hear of it under the bell; one of them approves it on Admin → Events (Admin::EventsController#featured).
  module FeaturedRequest
    extend self

    # After the organizer saved the event: nothing unless the request itself changed.
    def record(event)
      return unless event.saved_change_to_featured_requested?

      Audit.record(:featured_requested, subject: event, event: event, requested: event.featured_requested)
      return unless event.featured_requested && !event.featured

      Notify.create_for(User.where(admin: true).ids, kind: "featured_requested", subject: event)
    end

    # An admin's word: featured or not, the request settled either way, and the organizer told.
    def decide(event, featured:)
      # Skips validations on purpose: an event that is otherwise invalid can still be featured.
      event.update_columns(featured: featured, featured_requested: featured, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      Audit.record("featured_changed", subject: event, event: event, featured: featured)
      kind = featured ? "featured_approved" : "featured_declined"
      Notify.create_for([event.event_organizer&.user_id], kind: kind, subject: event)
    end
  end
end
