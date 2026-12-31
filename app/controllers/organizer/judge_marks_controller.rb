# frozen_string_literal: true

module Organizer
  # What a judge says about a table of the Judge Center: watching it, or leaving it. A page open since before the table
  # ended is answered with a sentence.
  class JudgeMarksController < OrganizerController
    allow_roles :organizer, :judge

    ALERTS = { over: "judge_mark_over", gone: "table_gone", ended: "judge_mark_ended",
               not_yours: "not_allowed" }.freeze

    rescue_from JudgeMarks::Refused do |refused|
      back_to_center(alert: t("flash.alert.#{ALERTS.fetch(refused.reason)}"))
    end

    def create
      return back_to_center(alert: t("flash.alert.judge_center_off")) unless event.judge_center_enabled

      JudgeMarks::Watch.call(event: event, pod: there(event.pods, params.expect(:pod_id), :gone), judge: current_user,
                             reason: JudgeMark::REASONS.find { |reason| reason == params[:reason] })
      back_to_center
    end

    def destroy
      JudgeMarks::Leave.call(mark: there(event.judge_marks, params.expect(:id), :ended), by: current_user)
      back_to_center
    end

    private

    # The event's own record: 404 for another event's, refused when it is not there any more (its round was undone).
    def there(scope, id, reason)
      record = scope.find_by(id: id)
      return record if record
      raise ActiveRecord::RecordNotFound if scope.klass.exists?(id)

      raise JudgeMarks::Refused, reason
    end

    def event = @event ||= staffed_event
    def back_to_center(**) = redirect_to(helpers.judge_center_path_for(event), status: :see_other, **)
  end
end
