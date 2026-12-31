# frozen_string_literal: true

module Community
  # Where these accounts stand in these events, in three questions: :registered (any entry: playing, waiting or
  # dropped), else :judging (who cannot play in it), else :declined ("I can't go"), else :invited, else nil.
  class Answers
    def initialize(events, user_ids)
      @event_ids = events.map(&:id)
      @user_ids = user_ids
    end

    def of(event_id, user_id)
      return :registered if registered.include?([event_id, user_id])
      return :judging if judging.include?([event_id, user_id])
      return unless invitations.key?([event_id, user_id])

      invitations[[event_id, user_id]] ? :declined : :invited
    end

    private

    def registered
      @registered ||= EventParticipant.joins(:player).where(event_id: @event_ids, players: { user_id: @user_ids })
        .pluck(:event_id, "players.user_id").to_set
    end

    def judging
      @judging ||= EventStaff.judges.where(event_id: @event_ids, user_id: @user_ids).pluck(:event_id, :user_id).to_set
    end

    # { [event id, user id] => when they said no }
    def invitations
      @invitations ||=
        EventInvitation.where(event_id: @event_ids, user_id: @user_ids)
          .pluck(:event_id, :user_id, :declined_at).to_h do |event_id, user_id, declined|
          [[event_id, user_id],
           declined]
        end
    end
  end
end
