# frozen_string_literal: true

module Collaborations
  # The event's owner asks another organizer account to organize the event with them. A declined or ended
  # collaboration is asked again (the same row); one waiting or accepted is refused. give_access: accepting also
  # puts the organization's person on the Staff as an organizer.
  class Invite
    def self.call(**) = new(**).call

    def initialize(event:, organizer:, give_access:, by:)
      @event = event
      @organizer = organizer
      @give_access = ActiveModel::Type::Boolean.new.cast(give_access) ? true : false
      @by = by
    end

    def call
      check!
      collab = EventCollaboration.transaction { save_row }
      Audit.record(:event_collab_invited, actor: @by, subject: collab, event: @event, organizer_id: @organizer.id)
      Notify.create_for([@organizer.user_id], kind: "event_collab_invited", subject: collab)
      collab
    end

    private

    # A new row, or a declined or ended one asked again; one waiting or accepted is refused.
    def save_row
      row = EventCollaboration.lock.find_or_initialize_by(event: @event, event_organizer: @organizer)
      Collaborations.refuse!("already") if row.persisted? && row.state.in?(%w[pending accepted])
      row.update!(state: "pending", give_access: @give_access, invited_by: @by, responded_at: nil, ended_at: nil,
                  event_staff: nil)
      row
    end

    def check!
      Collaborations.refuse!("not_found") if @organizer.nil?
      Collaborations.refuse!("self") if @organizer.id == @event.event_organizer_id
      return unless @organizer.suspended? || @organizer.user.nil? || @organizer.user.anonymized?

      Collaborations.refuse!("not_active")
    end
  end
end
