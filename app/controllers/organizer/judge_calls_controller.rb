# frozen_string_literal: true

module Organizer
  # The Judge Center of one event, worked by its organizers and judges: the calls waiting (oldest first) and the
  # ones a judge is on, who is where, the round's tables (penalties, extra time) and the calls that are over.
  class JudgeCallsController < OrganizerController
    allow_roles :organizer, :judge

    before_action :require_judge_center, only: :create

    def index
      @tournament = load_tournament
      @tournament.judge_calls.stale.find_each(&:expire!)
      @desk = JudgeCalls::Desk.new(@tournament)
      @infractions = Infraction.where(event: @tournament).group(:player_id).count
      @bell_off = @tournament.judge_call_mutes.exists?(user: current_user)
    end

    # A table called a judge without pressing the button: a judge opens the call for it, waiting or already given
    # to one of the event's judges.
    def create
      pod = load_tournament.pods.find(params.expect(:pod_id))
      open_call_for(pod)
      redirect_to judge_center_path, notice: t("flash.notice.judge_call_added", table: pod.number)
    rescue ActiveRecord::RecordInvalid
      redirect_to judge_center_path, alert: t("flash.alert.judge_call_closed")
    end

    def acknowledge
      transition(:acknowledge!, "flash.notice.judge_call_acknowledged")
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
                  notice: t("rounds.extra_time_set", table: call.pod.number, minutes: call.pod.extra_time)
    rescue ActiveRecord::RecordInvalid
      redirect_to judge_center_path, alert: t("flash.alert.judge_call_closed")
    end

    # give_time: the stopwatch's time goes to the table as the call closes (the Resolved pop-up's first answer).
    def close
      load_call.close!(by: current_user, give_time: params[:give_time].present?)
      redirect_to judge_center_path, notice: t("flash.notice.judge_call_closed")
    rescue ActiveRecord::RecordInvalid
      redirect_to judge_center_path, alert: t("flash.alert.judge_call_closed")
    end

    # Turns the viewer's bell for this event's judge calls off, or back on.
    def bell
      mutes = load_tournament.judge_call_mutes
      muted = mutes.find_by(user: current_user)
      muted ? muted.destroy! : mutes.create!(user: current_user)
      redirect_to judge_center_path, notice: t(muted ? "flash.notice.judge_bell_on" : "flash.notice.judge_bell_off")
    end

    private

    def require_judge_center
      return if load_tournament.judge_center_enabled

      redirect_to judge_center_path, alert: t("flash.alert.judge_center_off")
    end

    def open_call_for(pod)
      call = JudgeCalls::Open.call(event: pod.event, pod: pod, except: [current_user.id],
                                   reason: t("organizer.judge_calls.opened_by", name: current_user.name))
      call.assign!(to: judge_to_assign) if params[:user_id].present?
    end

    def judge_to_assign
      JudgeCalls::Desk.new(load_tournament).judges.find { |user| user.id == params[:user_id] } ||
        raise(ActiveRecord::RecordInvalid)
    end

    def transition(event, notice)
      load_call.public_send(event, by: current_user)
      redirect_to judge_center_path, notice: t(notice)
    rescue ActiveRecord::RecordInvalid
      redirect_to judge_center_path, alert: t("flash.alert.judge_call_closed")
    end

    def load_call
      load_tournament.judge_calls.find(params.expect(:id))
    end

    def load_tournament
      @load_tournament ||= Tournament.staffed_by(current_user).with_attached_cover.find(params.expect(:tournament_id))
    end

    def judge_center_path
      organizer_tournament_judge_calls_path(params.expect(:tournament_id))
    end
  end
end
