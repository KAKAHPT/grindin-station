# frozen_string_literal: true

module Collaborations
  # The invited organization accepts or declines. Accepting with give_access puts its person on the event's Staff
  # as an organizer, unless they are on it already (their row is left as it is); a Staff row the event refuses (they
  # play in it) leaves the collaboration accepted without access. The event's owner is told either way.
  class Answer
    def self.call(**) = new(**).call

    def initialize(collaboration:, accept:, by:)
      @collab = collaboration
      @accept = accept
      @by = by
    end

    def call
      Collaborations.refuse!("not_yours") unless Collaborations.person(@collab)&.id == @by&.id
      EventCollaboration.transaction do
        @collab.lock!
        Collaborations.refuse!("not_waiting") unless @collab.pending?
        @collab.update!(state: @accept ? "accepted" : "declined", responded_at: Time.current,
                        event_staff: (give_access if @accept))
      end
      tell_host
      @collab
    end

    private

    def give_access
      return unless @collab.give_access?
      return if @collab.event.event_staff.exists?(user_id: @by.id)

      # Invited by name: their e-mail stays theirs on the Staff page.
      staff = @collab.event.event_staff.new(user: @by, role: "organizer", by_name: true)
      staff.save ? staff : nil
    end

    # The event's owner, and once it is accepted the people who follow the organization.
    def tell_host
      kind = @accept ? "event_collab_accepted" : "event_collab_declined"
      Audit.record(kind, actor: @by, subject: @collab, event: @collab.event)
      to = @collab.invited_by_id || Collaborations.host_person(@collab)&.id
      Notify.create_for([to].compact, kind: kind, subject: @collab)
      Follows::NewEventJob.perform_later(@collab) if @accept
    end
  end
end
