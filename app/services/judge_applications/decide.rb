# frozen_string_literal: true

module JudgeApplications
  # The event's owner answers. Accepting puts the judge on the event's Staff, their e-mail kept to themselves; the judge
  # is told either way.
  class Decide
    def self.call(**) = new(**).call

    def initialize(application:, accept:, by:)
      @application = application
      @accept = accept
      @by = by
    end

    def call
      staff =
        @application.with_lock do
          JudgeApplications.refuse!("answered") unless @application.pending?
          @application.update!(state: answer, decided_by: @by, decided_at: Time.current)
          add_to_staff if @accept
        end
      tell(staff)
      @application
    end

    private

    def answer = @accept ? "accepted" : "declined"

    def add_to_staff
      JudgeApplications.refuse!("gone") unless @application.user.judge?
      staff = @application.event.event_staff.new(user: @application.user, role: "judge", by_name: true)
      return staff if staff.save

      JudgeApplications.refuse!(staff.errors.of_kind?(:base, :plays_in_event) ? "they_play" : "already_staff")
    end

    def tell(staff)
      event = @application.event
      Audit.record(:"judge_application_#{answer}", actor: @by, subject: @application, event: event)
      if staff
        Audit.record(:staff_added, actor: @by, subject: staff, event: event, user_id: staff.user_id, role: "judge")
      end
      Notify.create_for([@application.user_id], kind: "judge_application_#{answer}", subject: @application)
    end
  end
end
