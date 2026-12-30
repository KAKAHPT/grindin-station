# frozen_string_literal: true

module JudgeApplications
  # The event's owner answers, under the event's lock as whoever registers takes it, so nobody ends up playing and
  # judging. Accepting puts the judge on the event's Staff, their e-mail kept to themselves; they are told either way.
  class Decide
    def self.call(**) = new(**).call

    def initialize(application:, accept:, by:)
      @application = application
      @accept = accept
      @by = by
    end

    def call
      tell(@application.event.with_lock(Round::STEP_LOCK) { @application.with_lock { decide } })
      @application
    rescue ActiveRecord::RecordNotUnique # put on the staff by hand in the same moment
      JudgeApplications.refuse!("already_staff")
    end

    private

    # The new staff row, when accepted.
    def decide
      JudgeApplications.refuse!("answered") unless @application.pending?
      JudgeApplications.refuse!("closed") if @accept && !@application.event.answers_judges?
      @application.update!(state: answer, decided_by: @by, decided_at: Time.current)
      add_to_staff if @accept
    end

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
      kind = "judge_application_#{answer}"
      Notify.create_for([@application.user_id], kind: kind, subject: staff || @application)
    end
  end
end
