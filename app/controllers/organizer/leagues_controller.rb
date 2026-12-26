# frozen_string_literal: true

module Organizer
  class LeaguesController < OrganizerController # rubocop:disable Metrics/ClassLength -- the league and its desk
    include NewEventForm
    include SameMoment

    # Creating a league takes an organizer profile; the rest goes by the role on that league: its owner and the
    # staff they named (EventStaff). organizer: everything but the staff list; judge: results, corrections,
    # cancellations and the roster; scorekeeper: results, corrections and cancellations; caster: reads only.
    SCORERS = %i[organizer judge scorekeeper].freeze
    # What a tab of an open-tables league loads on top of the desk's own lists (load_tab).
    TAB_LOADERS = { "feed" => :load_feed, "standings" => :load_standings, "players" => :load_roster,
                    "discord" => :load_discord }.freeze

    require_organizer only: %i[new create]
    public_actions :index
    allow_roles :organizer, :judge, :scorekeeper, :caster, only: :show
    allow_roles :organizer, only: %i[edit update transition create_pickup_pod]
    allow_roles(*SCORERS, only: %i[decide_cancel cancel_table enter_result decide_correction close_cut_round
                                   paid_participant])
    allow_roles :organizer, :judge, only: %i[drop_participant readmit_participant]
    require_owner only: %i[add_staff remove_staff head_judge_staff]

    layout "application"

    def index
      @leagues = League.with_attached_cover.where.not(state: :canceled).staffed_by(current_user).preload(:rounds)
      Event.load_players_counts(@leagues)
    end

    def show
      @league = League.staffed_by(current_user).preload(
        rounds: :pods,
        event_participants: { player: :user }
      ).find(params[:id])
      @tab = params[:tab].presence_in(%w[players feed standings details edit staff judge discord]) || "tables"
      load_tab if @league.play_mode_open_tables?
    rescue ActiveRecord::RecordNotFound
      redirect_to [:organizer, :leagues], alert: t("flash.alert.not_authorized_league")
    end

    def new
      @league = new_event(League)
    end

    def edit
      @league = League.staffed_by(current_user).find params[:id]
    end

    def create
      attributes = league_params
      circuit_choice = take_circuit_choice(attributes)
      @league = League.create!(attributes.merge(event_organizer: current_organizer))

      event_created(@league)
      apply_circuit_choice(@league, circuit_choice)
    rescue ActiveRecord::RecordInvalid => e
      @league = League.new(league_params.merge(event_organizer: current_organizer))
      @league.errors.add(:base, e.message)
      render :new, status: :unprocessable_entity
    end

    def update
      @league = League.staffed_by(current_user).find(params[:id])
      attributes = league_params
      circuit_choice = take_circuit_choice(attributes)
      @league.attributes = attributes

      if @league.save
        audit_update

        redirect_to [:organizer, @league], notice: t("flash.notice.league_updated")
        apply_circuit_choice(@league, circuit_choice)
      else
        render :edit, status: :unprocessable_entity
      end
    end

    SCORING = %i[play_mode starting_points wager_percentage draw_rule].freeze
    STEPS = { "play" => :start, "closing" => :close, "reopen" => :reopen, "finals" => :make_cut,
              "finished" => :finish, "canceled" => :cancel }.freeze

    # The league's steps: start, close, reopen, make the cut, finish, cancel (Leagues::Lifecycle).
    def transition # rubocop:disable Metrics/AbcSize
      @league = League.staffed_by(current_user).find(params[:id])
      step = STEPS.fetch(params[:to].to_s) { raise Leagues::Lifecycle::NotAllowed, "unknown" }
      shown = { size: params[:size].to_i } if step == :make_cut && params[:size].present?
      Leagues::Lifecycle.public_send(step, @league, by: current_user, **shown.to_h)
      # Canceled, its pages are gone: the ones open stay as they are, as a tournament's.
      Turbo::StreamsChannel.broadcast_refresh_later_to(@league, :tables) unless @league.canceled?
      # "Make cut" with nobody qualified finishes the league by the standings.
      done = @league.finished? ? "finished" : params[:to]
      redirect_to [:organizer, @league], notice: t("league_desk.n_#{done}")
    rescue Leagues::Lifecycle::NotAllowed => e
      redirect_to [:organizer, @league], alert: t("league_desk.e_#{e.message}", default: t("league_desk.e_transition"))
    end

    # Approves or refuses a table's cancellation request.
    def decide_cancel # rubocop:disable Metrics/AbcSize
      @league = League.staffed_by(current_user).find(params[:id])
      table = @league.league_tables.find(params[:table_id])
      approve = params[:approve] == "1"
      Leagues::Tables::DecideCancel.call(table: table, by: current_user, approve: approve)
      Turbo::StreamsChannel.broadcast_refresh_later_to(@league, :tables)
      redirect_to [:organizer, @league], notice: t("league_desk.n_#{approve ? 'approved' : 'refused'}")
    rescue Leagues::Tables::NotAllowed
      redirect_to [:organizer, @league], alert: t("league_desk.e_transition")
    end

    # The organizer cancels a full table still to finish, with a reason: the game counts for nothing.
    def cancel_table # rubocop:disable Metrics/AbcSize
      @league = League.staffed_by(current_user).find(params[:id])
      table = @league.league_tables.find(params[:table_id])
      Leagues::Tables::DecideCancel.void(table: table, by: current_user, reason: params[:reason])
      Turbo::StreamsChannel.broadcast_refresh_later_to(@league, :tables)
      redirect_to [:organizer, @league], notice: t("league_desk.n_approved")
    rescue Leagues::Tables::NotAllowed => e
      redirect_to [:organizer, @league], alert: t("leagues.tables.not_allowed.#{e.message}")
    end

    # The organizer takes a player out of the league (Leagues::Leave).
    def drop_participant # rubocop:disable Metrics/AbcSize
      @league = League.staffed_by(current_user).find(params[:id])
      participant = @league.event_participants.where(dropped: false).find(params[:participant_id])
      Leagues::Leave.call(league: @league, participant: participant, by: current_user)
      Turbo::StreamsChannel.broadcast_refresh_later_to(@league, :tables)
      redirect_to organizer_league_path(@league, tab: "players"),
                  notice: t("league_desk.n_dropped", name: participant.name)
    rescue Leagues::Tables::NotAllowed => e
      redirect_to [:organizer, @league], alert: t("leagues.tables.not_allowed.#{e.message}")
    end

    # A player who left (or was taken out) asks the organization to come back: the organizer readmits them, with the
    # points and games they had, or on the waiting list if they were on it. Not once the cut is made.
    def readmit_participant # rubocop:disable Metrics/AbcSize
      @league = League.staffed_by(current_user).find(params[:id])
      participant = @league.event_participants.where(dropped: true).find(params[:participant_id])
      over = @league.finals? || @league.finished?
      return redirect_to [:organizer, @league], alert: t("league_desk.e_transition") if over

      Registrations::UndoDrop.call(participant: participant)
      Audit.record(:participant_readmitted, actor: current_user, subject: participant, event: @league,
                                            participant_id: participant.id)
      Turbo::StreamsChannel.broadcast_refresh_later_to(@league, :tables)
      redirect_to organizer_league_path(@league, tab: "players"),
                  notice: readmitted_notice(participant)
    end

    def readmitted_notice(participant)
      return t("league_desk.n_readmitted", name: participant.name) unless participant.waitlisted?

      t("flash.notice.drop_undone_waitlist", name: participant.name, position: participant.waitlist_position)
    end
    private :readmitted_notice

    # Whether a player paid the league's entry, marked on the Players tab on the day (owner, 2026-12-09), as the
    # tournament roster does; organizer, judge and scorekeeper.
    def paid_participant
      @league = League.staffed_by(current_user).find(params[:id])
      @league.event_participants.find(params[:participant_id]).update!(paid: params[:paid] == "1")
      redirect_to organizer_league_path(@league, tab: "players"), notice: t("flash.notice.update_successful")
    end

    GAME_STATES = %w[play closing closed].freeze

    # The organizer enters (or corrects) the result of a league game or of a cut table: params[:result] is the
    # winner's participant id or "draw". A league game only until the cut is made (it would change who made
    # it); a cut table only while its round is open.
    def enter_result # rubocop:disable Metrics/AbcSize
      @league = League.staffed_by(current_user).find(params[:id])
      pod = Pod.joins(:round).where(rounds: { event_id: @league.id }).find(params[:pod_id])
      winner = pod.event_participants.find_by(id: params[:result]) unless params[:result] == "draw"
      if winner.nil? && params[:result] != "draw"
        return redirect_to [:organizer, @league], alert: t("leagues.tables.not_allowed.invalid_result")
      end

      unless apply_result(pod, winner)
        return redirect_to [:organizer, @league], alert: t("league_desk.e_transition")
      end

      Turbo::StreamsChannel.broadcast_refresh_later_to(@league, :tables)
      # A result changed from the Feed tab comes back to it.
      redirect_to organizer_league_path(@league, tab: params[:tab].presence_in(%w[feed])),
                  notice: t("league_desk.n_result")
    rescue Results::NotAllowed => e
      redirect_to [:organizer, @league], alert: t("results.not_allowed.#{e.message}")
    end

    # In turn with whoever reports at the table (it first, as SettlePod), and with whoever makes the cut or closes its
    # round: after that it changes nothing (false).
    def apply_result(pod, winner)
      Pod.transaction do
        pod.lock!
        @league.lock!(Round::STEP_LOCK)
        next false unless result_open?(pod.round)

        Results::Apply.call(pod: pod, type: winner ? "Win" : "Draw", winner: winner, by: current_user)
        pod.clear_report_state!
        true
      end
    end

    def result_open?(round)
      return @league.state.in?(GAME_STATES) unless round.is_a?(LeagueCutRound)

      @league.finals? && round.finished_at.nil?
    end
    private :apply_result, :result_open?

    # Answers a correction request: params[:result] is the winner's participant id, "draw" or "keep".
    def decide_correction # rubocop:disable Metrics/AbcSize
      @league = League.staffed_by(current_user).find(params[:id])
      table = @league.league_tables.find(params[:table_id])
      Leagues::Tables::ResolveCorrection.call(table: table, by: current_user, result: params[:result])
      Turbo::StreamsChannel.broadcast_refresh_later_to(@league, :tables)
      redirect_to [:organizer, @league], notice: t("league_desk.n_correction_#{table.correction_state}")
    rescue Results::NotAllowed => e
      redirect_to [:organizer, @league], alert: t("results.not_allowed.#{e.message}")
    rescue Leagues::Tables::NotAllowed
      redirect_to [:organizer, @league], alert: t("league_desk.e_transition")
    end

    # Every table of the cut round has its winner: the round is closed and the next one (or the end) follows.
    def close_cut_round # rubocop:disable Metrics/AbcSize
      @league = League.staffed_by(current_user).find(params[:id])
      round = @league.rounds.where(type: "LeagueCutRound").find(params[:round_id])
      if round.close!
        Turbo::StreamsChannel.broadcast_refresh_later_to(@league, :tables)
        return redirect_to [:organizer, @league], notice: t("league_desk.n_round_closed")
      end

      # Closed already (a second click, two staff at once): back to the league, nothing more to do.
      tables = round.blocking_pods.map(&:number).join(", ")
      redirect_to [:organizer, @league], alert: (t("rounds.cannot_close", tables: tables) unless round.past?)
    end

    # The owner names who works the league and in which role (by the e-mail of their account).
    def add_staff # rubocop:disable Metrics/AbcSize
      @league = League.for_organizer(current_organizer).find(params[:id])
      back = organizer_league_path(@league, tab: "staff")
      user = User.find_by(email_address: params.expect(event_staff: %i[email_address role])[:email_address])
      return redirect_to(back, alert: t("flash.alert.staff_user_not_found")) unless user

      staff = @league.event_staff.new(user: user, role: params[:event_staff][:role])
      return redirect_to(back, alert: staff.errors.full_messages.to_sentence) unless staff.save

      Audit.record(:staff_added, subject: staff, event: @league, user_id: staff.user_id, role: staff.role)
      Notify.create_for([user.id], kind: "staff_added", subject: staff)
      redirect_to back, notice: t("flash.notice.staff_added", name: user.name)
    end

    def head_judge_staff
      @league = League.for_organizer(current_organizer).find(params[:id])
      staff = @league.event_staff.find(params.expect(:staff_id))
      redirect_to organizer_league_path(@league, tab: "staff"), **mark_head_judge(staff, @league, params[:on] == "1")
    end

    def remove_staff
      @league = League.for_organizer(current_organizer).find(params[:id])
      staff = @league.event_staff.find(params.expect(:staff_id))
      staff.destroy!
      Audit.record(:staff_removed, subject: staff, event: @league, user_id: staff.user_id, role: staff.role)
      redirect_to organizer_league_path(@league, tab: "staff"), notice: t("flash.notice.staff_removed")
    end

    def create_pickup_pod
      @league = League.staffed_by(current_user).find(params[:id])
      Leagues::CreatePickupPodJob.perform_now(@league)
      redirect_to [:organizer, @league], notice: t("flash.notice.pickup_pod_created")
    rescue ActiveRecord::RecordNotFound
      redirect_to [:organizer, :leagues], alert: t("flash.alert.not_authorized_league")
    end

    private

    def page_again = [:organizer, @league || :leagues]

    # A step taken from the form, and a new end date (the league extended or shortened).
    def audit_update
      if @league.state_previously_changed?
        from, to = @league.state_previous_change
        Audit.record(:event_state_changed, subject: @league, event: @league, from: from, to: to)
      end
      return unless @league.end_time_previously_changed? && @league.playing?

      from, to = @league.end_time_previous_change
      Audit.record(:league_end_changed, actor: current_user, subject: @league, event: @league,
                                        from: from&.iso8601, to: to&.iso8601)
    end

    # The organizer's view of an open-tables league: the full tables still to finish (with any cancellation
    # asked) and, once closed, who qualifies for the cut.
    def load_desk
      @pending_tables = @league.league_tables.filled
        .preload(:cancel_requested_by,
                 pod: [{ round: :results }, { seatings: { event_participant: WhoHelper::WHO } }])
        .order(:filled_at).select(&:in_play?)
      @corrections = @league.league_tables.correction_pending
        .preload(:correction_requested_by, pod: [{ round: :results },
                                                 { seatings: { event_participant: { player: :user } } }])
        .order(:correction_requested_at).to_a
      @cut_field = @league.cut_field if @league.closed?
      @cut_round = LeagueCutRound.where(event: @league).order(:number)
        .preload(:results, pods: { seatings: { event_participant: { player: :user } } }).last
    end

    # What the open tab of an open-tables league needs, on top of the desk's own lists.
    def load_tab
      @owner = @league.event_organizer_id == current_organizer&.id
      load_desk
      load_judge_center
      @staff = @league.event_staff.includes(:user).order(:created_at) if @tab == "staff" && @owner
      loader = TAB_LOADERS[@tab]
      send(loader) if loader
    end

    # The Discord tab (the owner, module discord): the link and, once the bot is in a server, what it offers.
    def load_discord
      return @tab = "tables" unless @owner && Features.on?(:discord)

      @discord_link = @league.discord_link
      @discord_options = Discord::GuildOptions.new(@discord_link.guild_id) if @discord_link
    end

    # The calls waiting, for the note above the tabs, and on the Judge Center tab (the organizer and the judges) what
    # the tournaments' Judge Center shows: the calls, who is where, the tables in play, the latest calls.
    def load_judge_center
      @league.judge_calls.stale.find_each(&:expire!)
      @judge_waiting = @league.judge_calls.where(status: "open").count
      return unless @tab == "judge"
      # A scorekeeper or a caster has no Judge Center: the Tables tab instead.
      return @tab = "tables" unless staff_role(@league).in?(%w[organizer judge])

      @desk = JudgeCalls::Desk.new(@league)
      @infractions = Infraction.where(event: @league).group(:player_id).count
      @bell_off = @league.judge_call_mutes.exists?(user: current_user)
    end

    # The Feed tab: the league's finished games, latest first, 15 a page; each can be opened and changed.
    def load_feed
      @feed = @league.league_tables.filled.joins(pod: :round).where.not(rounds: { finished_at: nil })
        .order("rounds.finished_at DESC")
        .preload(pod: [{ round: :results }, { seatings: { event_participant: { player: :user } } }])
        .page(params[:page]).per(15)
    end

    # The Players tab: everyone by registration with their games counted, their place, and the chip picked.
    def load_roster
      @roster = EventParticipant.standings_for(@league, avatars: true).sort_by(&:created_at)
      @roster_places = @league.standings_order.each_with_index.to_h { |participant, index| [participant.id, index + 1] }
      @roster_show = params[:show].presence_in(%w[unpaid suspended removed]) || "all"
    end

    # The Standings tab: the same table the players see (20 places a page, the same search box).
    def load_standings
      order = @league.standings_order
      @standings_query = params[:q].to_s.strip.first(60)
      @standings_places = helpers.standings_places(order)
      @standings = Kaminari.paginate_array(helpers.standings_matching(order, @standings_query)).page(params[:page])
        .per(::LeaguesController::STANDINGS_PER_PAGE)
    end

    def league_params
      params.expect(
        league: %i[
          name
          slug
          state
          description
          start_time
          end_time
          minimum_participants
          maximum_participants
          prizes
          address
          country
          time_zone
          schedule
          rules
          price
          currency
          wager_percentage
          play_mode
          circuit_id
          cover
          starting_points
          draw_rule
          top_cut_size
          min_games_for_cut
          max_games_per_week
          max_games_vs_same_opponent
          round_minutes
          result_confirmation
          live_counter_enabled
          pods_of_three
          judge_center_enabled
          registration_mode
          online
          discord_invite_url
          registration_opens_at
          unlisted
          player_names
        ]
      ).except(*locked_params)
    end

    # State changes go through #transition; the scoring is fixed once games count.
    def locked_params
      league = @league
      return [:state] unless league&.persisted?
      return [] unless league.play_mode_open_tables?

      league.playing? || league.finished? ? [:state, *SCORING, :top_cut_size] : [:state]
    end
  end
end
