# frozen_string_literal: true

module Organizer
  # The Judge Center of one event, worked by its organizers and judges: the calls waiting (oldest first) and the
  # ones a judge is on, who is where, the round's tables (penalties, extra time) and the calls that are over. A
  # tournament's is this page (index); a league's is the Judge Center tab of the league page, worked by the same
  # actions (organizer_league_judge_call_*).
  class JudgeCallsController < OrganizerController
    allow_roles :organizer, :judge

    before_action :require_judge_center, only: :create

    def index
      @tournament = load_event
      @tournament.judge_calls.stale.find_each(&:expire!)
      @desk = JudgeCalls::Desk.new(@tournament)
      @infractions = Infraction.where(event: @tournament).group(:player_id).count
      @bell_off = @tournament.judge_call_mutes.exists?(user: current_user)
    end

    # A table called a judge without pressing the button: a judge opens the call for it, waiting or already given
    # to one of the event's judges.
    def create # rubocop:disable Metrics/AbcSize
      pod = load_event.pods.find(params.expect(:pod_id))
      return old_table if JudgeCalls::Desk.new(pod.round.event).left_behind?(pod)

      open_call_for(pod)
      redirect_to judge_center_path, notice: t("flash.notice.judge_call_added", table: helpers.judge_table_name(pod))
    rescue ActiveRecord::RecordInvalid
      redirect_to judge_center_path, alert: t("flash.alert.judge_call_closed")
    end

    def acknowledge
      call = load_call
      call.acknowledge!(by: current_user)
      redirect_to judge_center_path, notice: t("flash.notice.judge_call_acknowledged")
    rescue ActiveRecord::RecordInvalid
      not_yours(call.reload)
    end

    # The head judge sends one of the event's judges to the call.
    def assign
      judge = judge_to_assign
      load_call.assign!(to: judge)
      redirect_to judge_center_path, notice: t("flash.notice.judge_call_assigned", name: judge.name)
    rescue ActiveRecord::RecordInvalid
      redirect_to judge_center_path, alert: t("flash.alert.judge_call_closed")
    end

    # The judge's stopwatch at the table: the first press starts it, the second stops it.
    def timer
      call = load_call
      call.timer_started_at ? call.stop_timer! : call.start_timer!
      redirect_to judge_center_path
    rescue ActiveRecord::RecordInvalid
      redirect_to judge_center_path, alert: t("flash.alert.judge_call_closed")
    end

    # The time measured goes to the table as extra time.
    def give_time
      call = load_call
      call.give_time!
      redirect_to judge_center_path,
                  notice: t("rounds.extra_time_set", table: helpers.judge_table_name(call.pod),
                                                     minutes: call.pod.extra_time)
    rescue ActiveRecord::RecordInvalid
      redirect_to judge_center_path, alert: t("flash.alert.judge_call_closed")
    end

    # give_time: the stopwatch's time goes to the table as the call closes (the Resolved pop-up's first answer).
    # Resolved: minutes (picked or typed in the pop-up, 1 to PodsController::CUSTOM_TIME_MAX) go to the table as
    # extra time; anything else typed there is refused and the call stays open.
    def close
      minutes = resolve_minutes
      return redirect_to(judge_center_path, alert: t("organizer.judge_calls.custom_time_refused")) if minutes == false

      load_call.close!(by: current_user, give_time: params[:give_time].present?, minutes: minutes)
      redirect_to judge_center_path, notice: t("flash.notice.judge_call_closed")
    rescue ActiveRecord::RecordInvalid
      redirect_to judge_center_path, alert: t("flash.alert.judge_call_closed")
    end

    # Turns the viewer's bell for this event's judge calls off, or back on.
    def bell
      mutes = load_event.judge_call_mutes
      muted = mutes.find_by(user: current_user)
      muted ? muted.destroy! : mutes.create!(user: current_user)
      redirect_to judge_center_path, notice: t(muted ? "flash.notice.judge_bell_on" : "flash.notice.judge_bell_off")
    end

    private

    # The page goes to the next round by itself; a table chosen before that is not being played any more.
    def old_table = redirect_to(judge_center_path, alert: t("flash.alert.judge_call_old_table"))

    # nil without minutes, the whole number when it is in range, false when refused.
    def resolve_minutes
      return nil if params[:minutes].blank?

      minutes = Integer(params[:minutes].to_s, 10, exception: false)
      minutes&.between?(1, PodsController::CUSTOM_TIME_MAX) ? minutes : false
    end

    def require_judge_center
      return if load_event.judge_center_enabled

      redirect_to judge_center_path, alert: t("flash.alert.judge_center_off")
    end

    def open_call_for(pod)
      call = JudgeCalls::Open.call(event: pod.event, pod: pod, except: [current_user.id],
                                   detail: { kind: "opened_by", name: current_user.name })
      call.assign!(to: judge_to_assign) if params[:user_id].present?
    end

    def judge_to_assign
      JudgeCalls::Desk.new(load_event).judges.find { |user| user.id == params[:user_id] } ||
        raise(ActiveRecord::RecordInvalid)
    end

    # Another judge was first: who it is. Pressed twice by the same one, the call is theirs all the same.
    def not_yours(call)
      judge = call.acknowledged_by if call.acknowledged?
      return redirect_to(judge_center_path, alert: t("flash.alert.judge_call_closed")) if judge.nil?
      return redirect_to(judge_center_path, notice: t("flash.notice.judge_call_acknowledged")) if judge == current_user

      redirect_to judge_center_path, alert: t("flash.alert.judge_call_taken", name: judge.name)
    end

    def load_call
      load_event.judge_calls.find(params.expect(:id))
    end

    def load_event
      @load_event ||= staffed_event
    end

    def judge_center_path
      helpers.judge_center_path_for(load_event)
    end
  end
end
