# frozen_string_literal: true

module Organizer
  # What a judge says about a table of the Judge Center: watching it, or that nobody is there; and takes back. A page
  # open since before the table ended is answered with a sentence.
  class JudgeMarksController < OrganizerController
    allow_roles :organizer, :judge

    ALERTS = { over: "judge_mark_over", not_started: "judge_mark_not_started", gone: "table_gone",
               ended: "judge_mark_ended", not_yours: "not_allowed", taken: "judge_mark_taken" }.freeze

    rescue_from JudgeMarks::Refused do |refused|
      name = refused.name || t("organizer.judge_tools.removed_user")
      back_to_center(alert: t("flash.alert.#{ALERTS.fetch(refused.reason)}", name: name))
    end

    def create
      return back_to_center(alert: t("flash.alert.judge_center_off")) unless event.judge_center_enabled

      put_on(there(event.pods, params.expect(:pod_id), :gone))
      back_to_center
    end

    def destroy
      mark = there(event.judge_marks, params.expect(:id), :ended)
      (mark.kind == "nobody" ? JudgeMarks::Undo : JudgeMarks::Leave).call(mark: mark, by: current_user)
      back_to_center
    end

    private

    def put_on(pod)
      return JudgeMarks::Nobody.call(event: event, pod: pod, judge: current_user) if params[:kind] == "nobody"

      JudgeMarks::Watch.call(event: event, pod: pod, judge: current_user,
                             reason: JudgeMark::REASONS.find { |reason| reason == params[:reason] })
    end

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
