# frozen_string_literal: true

module Collaborations
  # Either side stops a collaboration, waiting or accepted: the event's owner removes it, or the organization
  # leaves. The organizer access it gave goes with it; the other side is told.
  class End
    def self.call(**) = new(**).call

    def initialize(collaboration:, by:)
      @collab = collaboration
      @by = by
    end

    def call
      leaving = Collaborations.person(@collab)&.id == @by&.id
      EventCollaboration.transaction do
        @collab.lock!
        Collaborations.refuse!("not_live") unless @collab.state.in?(%w[pending accepted])
        @collab.event_staff&.destroy!
        @collab.update!(state: "ended", ended_at: Time.current, event_staff: nil)
      end
      tell(leaving)
      @collab
    end

    private

    def tell(leaving)
      kind = leaving ? "event_collab_left" : "event_collab_removed"
      Audit.record(kind, actor: @by, subject: @collab, event: @collab.event)
      host = @collab.invited_by_id || Collaborations.host_person(@collab)&.id
      to = leaving ? host : @collab.event_organizer.user_id
      Notify.create_for([to].compact, kind: kind, subject: @collab)
    end
  end
end
