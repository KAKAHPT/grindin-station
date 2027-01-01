# frozen_string_literal: true

module Organizer
  # The Judge Center of one event, worked by its organizers and judges: the calls waiting (oldest first) and the
  # ones a judge is on, who is where, the round's tables (penalties, extra time) and the calls that are over. A
  # tournament's is this page (index); a league's is the Judge Center tab of the league page, worked by the same
  # actions (organizer_league_judge_call_*).
  class JudgeCallsController < OrganizerController # rubocop:disable Metrics/ClassLength -- one short action per button
    allow_roles :organizer, :judge

    before_action :require_judge_center, only: :create

    ALERTS = { passed: "judge_call_passed", waiting: "judge_call_waiting", taken: "judge_call_taken",
               yourself: "judge_ask_yourself", ruling: "judge_ask_ruling" }.freeze

    rescue_from JudgeCalls::Refused do |refused|
      key = ALERTS[refused.reason]
      name = refused.name || t("organizer.judge_tools.removed_user")
      redirect_to judge_center_path, alert: key ? t("flash.alert.#{key}", name: name) : over_alert
    end

    def index # rubocop:disable Metrics/AbcSize
      @tournament = load_event
      @tournament.judge_calls.stale.find_each(&:expire!)
      @desk = JudgeCalls::Desk.new(@tournament)
      @rounds = @tournament.rounds.published.order(:number).to_a
      @past = past_round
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
      load_call.assign!(to: judge, by: current_user)
      redirect_to judge_center_path, notice: t("flash.notice.judge_call_assigned", name: judge.name)
    rescue ActiveRecord::RecordInvalid
      redirect_to judge_center_path, alert: over_alert
    end

    # The judge passes the call to the head judge, or to the organizer, with what they ruled.
    def ask_head
      asked = JudgeCalls::AskHead.call(call: load_call, by: current_user, ruling: params[:ruling],
                                       appeal: params[:appeal] == "1")
      redirect_to judge_center_path, notice: t("flash.notice.judge_call_asked", name: asked.display_name)
    end

    # The judge who asked has the call again.
    def take_back
      JudgeCalls::TakeBack.call(call: load_call, by: current_user)
      redirect_to judge_center_path, notice: t("flash.notice.judge_call_taken_back")
    end

    # The judge's stopwatch at the table: Start, Stop, and Resume after a stop.
    def timer
      load_call.timer!(params[:to])
      redirect_to judge_center_path
    rescue ActiveRecord::RecordInvalid
      redirect_to judge_center_path, alert: over_alert
    end

    # The time measured goes to the table as extra time.
    def give_time
      call = load_call
      call.give_time!
      redirect_to judge_center_path,
                  notice: t("rounds.extra_time_set", table: helpers.judge_table_name(call.pod),
                                                     minutes: call.pod.extra_time)
    rescue ActiveRecord::RecordInvalid
      redirect_to judge_center_path, alert: over_alert
    end

    # give_time: the stopwatch's time goes to the table as the call closes (the Resolved pop-up's first answer).
    # Resolved: minutes (picked or typed in the pop-up, 1 to PodsController::CUSTOM_TIME_MAX) go to the table as
    # extra time; anything else typed there is refused and the call stays open. outcome: on a call passed on, whether
    # the ruling was kept or changed.
    def close # rubocop:disable Metrics/AbcSize
      minutes = resolve_minutes
      return redirect_to(judge_center_path, alert: t("organizer.judge_calls.custom_time_refused")) if minutes == false

      call = load_call
      call.close!(by: current_user, give_time: params[:give_time].present?, minutes: minutes,
                  outcome: params[:outcome])
      redirect_to judge_center_path, notice: closed_notice(call, minutes)
    rescue ActiveRecord::RecordInvalid
      redirect_to judge_center_path, alert: over_alert
    end

    # Turns the viewer's bell for this event's judge calls off, or back on.
    def bell
      mutes = load_event.judge_call_mutes
      muted = mutes.find_by(user: current_user)
      muted ? muted.destroy! : mutes.create!(user: current_user)
      redirect_to judge_center_path, notice: t(muted ? "flash.notice.judge_bell_on" : "flash.notice.judge_bell_off")
    end

    private

    # The round to look at, an earlier one (?round=N) or, once the tournament is over with no call left open, its
    # last. nil is the round being played, whose address has no number: the page goes on to the next one by itself.
    def past_round
      earlier = @rounds[...-1].find { |round| round.number.to_s == params[:round] }
      return earlier if earlier || !@tournament.finished?

      @rounds.last if (@desk.waiting + @desk.in_progress).empty?
    end

    # Minutes picked for a table that had this call's time already: nothing more was given.
    def closed_notice(call, minutes)
      return t("flash.notice.judge_call_closed") if minutes.nil? || call.time_given == minutes

      t("flash.notice.judge_call_closed_had_time", minutes: call.time_given)
    end

    # Why nothing was done: it ran out with nobody taking it, or somebody dealt with it.
    def over_alert(call = load_call) = t("flash.alert.judge_call_#{call.unanswered? ? 'ran_out' : 'closed'}")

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
                                   detail: { kind: "opened_by", name: current_user.name,
                                             user_id: current_user.id })
      call.assign!(to: judge_to_assign) if params[:user_id].present?
    end

    def judge_to_assign
      JudgeCalls::Desk.new(load_event).judges.find { |user| user.id == params[:user_id] } ||
        raise(ActiveRecord::RecordInvalid)
    end

    # Another judge was first: who it is. Pressed twice by the same one, the call is theirs all the same.
    def not_yours(call)
      judge = call.acknowledged_by if call.acknowledged?
      return redirect_to(judge_center_path, alert: over_alert(call)) if judge.nil?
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
