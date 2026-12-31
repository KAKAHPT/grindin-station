# frozen_string_literal: true

module JudgeApplications
  # A verified judge asks to judge the event; its owner is told. Whoever plays the event or works it already cannot;
  # after a decline nobody asks again.
  class Apply
    def self.call(**) = new(**).call

    def initialize(event:, user:, message: nil)
      @event = event
      @user = user
      @message = message
    end

    def call
      check!
      application = JudgeApplication.transaction { save_row }
      Audit.record(:judge_application_sent, actor: @user, subject: application, event: @event)
      tell(application)
      application
    rescue ActiveRecord::RecordNotUnique # sent twice in the same moment
      JudgeApplications.refuse!("already")
    end

    private

    # One notice per judge: sent again, it takes the place of the earlier one.
    def tell(application)
      kind = "judge_application_received"
      Notification.where(subject: application, kind: kind).delete_all
      Notify.create_for([@event.event_organizer&.user_id], kind: kind, subject: application)
    end

    def check!
      JudgeApplications.refuse!("not_judge") unless @user.judge?
      JudgeApplications.refuse!("closed") unless @event.takes_judges?
      JudgeApplications.refuse!("on_staff") if @user.staff_role_for(@event)
      JudgeApplications.refuse!("plays") if EventStaff.plays?(@event, @user)
    end

    def save_row
      row = JudgeApplication.lock.find_or_initialize_by(event: @event, user: @user)
      JudgeApplications.refuse!("already") if row.pending? && row.persisted?
      JudgeApplications.refuse!("already") if row.declined?
      row.message = @message
      JudgeApplications.refuse!("too_long") unless row.valid?
      row.update!(state: "pending", decided_by: nil, decided_at: nil)
      row
    end
  end
end
