# frozen_string_literal: true

module People
  # The staff of an event: only its owner adds to it. The whole e-mail typed finds any account, a private one too.
  class StaffPlace < Place
    def self.at(id, viewer)
      event = Event.find_by(id: id) if id.present? && viewer.organizer?
      new(event, viewer) if event && event.event_organizer_id == viewer.event_organizer.id
    end

    def initialize(event, viewer)
      super(viewer)
      @event = event
    end

    def notes(users)
      @event.event_staff.where(user_id: users.map(&:id)).pluck(:user_id).index_with { I18n.t("people.on_staff") }
    end

    # The account picked from the list; else the one whose whole e-mail or @handle was typed.
    def find(id, text)
      return users.find_by(id: id) if id.present?
      return User.find_by(email_address: text) if by_email?(text)

      # A name alone may be somebody else's handle: it takes the @.
      users.find_by(handle: text.to_s.strip.delete_prefix("@").downcase) if text.to_s.strip.match?(/\A@./)
    end

    def by_email?(text) = text.to_s.strip.match?(/\A[^@\s]+@[^@\s]+\z/)
  end
end
