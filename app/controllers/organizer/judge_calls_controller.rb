# frozen_string_literal: true

module Organizer
  # The Judge Center of one event, worked by its organizers and judges: the calls waiting (oldest first) and the
  # ones a judge is on, who is where, the round's tables (penalties, extra time) and the calls that are over.
  class JudgeCallsController < OrganizerController
    allow_roles :organizer, :judge

    CLOSED_SHOWN = 20
    POD_PRELOAD = { seatings: { event_participant: { player: :user } } }.freeze

    def index
      @tournament = load_tournament
      @tournament.judge_calls.stale.find_each(&:expire!)
      load_calls
      @judges = judges(@tournament)
      @pods = current_pods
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

    def close
      transition(:close!, "flash.notice.judge_call_closed")
    end

    # Turns the viewer's bell for this event's judge calls off, or back on.
    def bell
      mutes = load_tournament.judge_call_mutes
      muted = mutes.find_by(user: current_user)
      muted ? muted.destroy! : mutes.create!(user: current_user)
      redirect_to judge_center_path, notice: t(muted ? "flash.notice.judge_bell_on" : "flash.notice.judge_bell_off")
    end

    private

    def load_calls
      calls = @tournament.judge_calls.includes(:acknowledged_by, pod: POD_PRELOAD, participant: { player: :user })
      @waiting = calls.where(status: "open").order(:created_at).to_a
      @in_progress = calls.where(status: "acknowledged").order(:acknowledged_at).to_a
      @over_calls = calls.over.order(closed_at: :desc).limit(CLOSED_SHOWN)
    end

    def open_call_for(pod)
      call = JudgeCalls::Open.call(event: pod.event, pod: pod, except: [current_user.id],
                                   reason: t("organizer.judge_calls.opened_by", name: current_user.name))
      call.assign!(to: judge_to_assign) if params[:user_id].present?
    end

    def judge_to_assign
      judges(load_tournament).find { |user| user.id == params[:user_id] } || raise(ActiveRecord::RecordInvalid)
    end

    # Who may take a call: the event's owner, then its staff organizers and judges.
    def judges(tournament)
      staff = tournament.event_staff.where(role: Notify::STAFF_ROLES).includes(:user).order(:created_at).map(&:user)
      [tournament.event_organizer.user, *staff].compact.uniq
    end

    # The tables of the round being played (the latest published one), but those already in a call above.
    def current_pods
      round = @tournament.rounds.published.order(:number).last
      return [] if round.nil?

      called = (@waiting + @in_progress).filter_map(&:pod_id)
      round.pods.includes(:round, POD_PRELOAD).where.not(id: called).order(:number)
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
