# frozen_string_literal: true

module Organizer
  class EventParticipantsController < OrganizerController # rubocop:disable Metrics/ClassLength
    # The dialog inside the modal frame; opened as a page (typed URL, reload, new tab), a whole page.
    layout :modal_layout
    DESK_ACTIONS = %i[update check_in undo_check_in check_in_all mark_paid mark_unpaid].freeze
    STATUSES = %w[enrolled checked_in waitlisted dropped].freeze
    # Roster filters on what the desk still has to do; each lists enrolled players only.
    DESK_FILTERS = {
      "not_checked_in" => ->(p) { !p.checked_in? },
      "no_decklist" => ->(p) { p.decklist.blank? },
      "unpaid" => ->(p) { !p.paid? }
    }.freeze

    allow_roles :organizer, :judge, :scorekeeper, :caster, only: :index
    allow_roles :organizer, :judge, :scorekeeper, only: DESK_ACTIONS
    allow_roles :organizer, :judge, except: [:index, *DESK_ACTIONS]

    # The Add player lookup is for an organizer typing, not for listing accounts.
    rate_limit to: 120, within: 1.minute, only: :search, by: -> { current_user.id },
               with: -> { render json: [], status: :too_many_requests }

    # Each player added by e-mail gets one from the site.
    rate_limit to: 120, within: 1.hour, only: :create, name: "add", by: -> { current_user.id },
               if: -> { params[:event_participant].try(:[], :player_email).present? },
               with: -> { redirect_to roster_path(load_tournament), alert: t("flash.alert.try_again_later") }

    helper_method :late_tables_for

    SCOREKEEPER_ATTRIBUTES = %w[checked_in paid].freeze
    ADD_MODES = %w[email name manual list].freeze
    # The "Several" tab: guests pasted one name per line.
    LIST_LIMIT = 200

    def index
      @event = load_tournament

      case @event.state
      when "registration_open", "registration_closed"
        @event_participants = roster_participants(@event).sort_by(&:name)
      else
        @event_participants = ranked_participants(@event)
      end

      @roster_counts = roster_counts(@event)
      @event_participants = filter_by_status(@event_participants)

      if params[:query].present?
        # By the name shown or the account's own (an event may show Discord names), accents ignored.
        @event_participants = helpers.standings_matching(@event_participants, params[:query])
      end

      @layout_mode = "modal"
      return unless params[:layout] == "application"

      @layout_mode = "application"
      render layout: "application"
    end

    def new
      @event_participant = EventParticipant.new(event: load_tournament)
      @late_tables = Tournaments::LateSeat.tables(@event_participant.event)
      @mode = "email"
    end

    # The Add player dialog's lookup (JSON): accounts by name or e-mail, flagged when already in the event.
    def search
      rows = Registrations::PlayerSearch.new(load_tournament, mode: params[:mode], text: params[:q]).call
      invited = params[:for] == "invite" ? load_tournament.event_invitations.pluck(:user_id) : []
      render json: rows.map { |row| player_row(invited: invited, **row) }
    end

    def create # rubocop:disable Metrics/PerceivedComplexity
      @event_participant = EventParticipant.new(event: load_tournament)
      @mode = params[:mode].presence_in(ADD_MODES) || "email"
      unless @event_participant.event.adds_players?
        return redirect_to roster_path(@event_participant.event), alert: t("flash.alert.registration_closed")
      end

      return create_list if @mode == "list"

      # Add player asks for no deck (2026-12-13): the player gives it on the event's You card.
      @event_participant.attributes = event_participant_params.except(:decklist, :commanders)
      @event_participant.added_by_organizer = picked_without_email?
      @event_participant.added_by_email = email_given_by_staff?

      # In turn with the player's own registration, which holds the event too.
      if picked_by_name? && email_given? && saved_in_turn?
        tell_by_mail if email_typed?
        redirect_to [:organizer, @event_participant.event, :event_participants, { layout: "application" }],
                    notice: added_notice
      else
        @late_tables = Tournaments::LateSeat.tables(@event_participant.event)
        render :new, status: :unprocessable_entity, layout: modal_layout
      end
    end

    def update
      @event = load_tournament
      @event_participant = load_event_participant(@event)
      return undo_drop if @event_participant.dropped? && update_params[:dropped] == "false"
      if @event.finished? && update_params[:dropped] == "true"
        return redirect_to(roster_path(@event), alert: t("flash.alert.event_finished"))
      end

      back = [:organizer, @event, :event_participants, { layout: "application" }]
      unless @event_participant.update(update_params)
        return redirect_to(back, alert: @event_participant.errors.map(&:message).uniq.to_sentence)
      end

      import_staff_deck(@event_participant)

      # TODO: stay in place or fix the updated item
      redirect_to back, notice: t("flash.notice.participant_#{@event_participant.dropped? ? 'dropped' : 'updated'}",
                                  name: @event_participant.name)
    end

    # Everyone enrolled who is not checked in yet, in one go.
    def check_in_all
      @event = load_tournament
      pending =
        @event.with_lock do # in turn with the start, which leaves out who is not checked in
          @event.event_participants.enrolled.where(checked_in: false).to_a
            .each { |participant| participant.update!(checked_in: true) }
        end
      redirect_to roster_path(@event), notice: t("flash.notice.checked_in_all", count: pending.size)
    end

    def check_in = desk_update(checked_in: true)
    def undo_check_in = desk_update(checked_in: false)
    def mark_paid = desk_update(paid: true)
    def mark_unpaid = desk_update(paid: false)

    # Accessibility: keeps the player at one table through the Swiss rounds (blank lets them move again).
    def fix_table
      @event = load_tournament
      participant = load_event_participant(@event)
      if participant.update(fixed_table: params[:fixed_table].presence)
        key = participant.fixed_table ? "table_fixed" : "table_unfixed"
        # The round already drawn keeps its tables.
        key = "table_fixed_next" if participant.fixed_table && @event.rounds.exists?(published: false)
        redirect_to roster_path(@event),
                    notice: t("flash.notice.#{key}", name: participant.name, table: participant.fixed_table)
      else
        redirect_to roster_path(@event), alert: t("flash.alert.table_fixed_taken", table: params[:fixed_table])
      end
    end

    # Round 1 is being played: the player takes the free seat of a table of three (Tournaments::LateSeat).
    def seat
      @event = load_tournament
      participant = load_event_participant(@event)
      pod = Tournaments::LateSeat.call(participant: participant, pod_id: params[:pod_id], by: current_user)
      redirect_to roster_path(@event), notice: seated_notice(participant, pod)
    rescue Tournaments::LateSeat::Refused
      redirect_to roster_path(@event), alert: t("flash.alert.late_seat_taken")
    end

    def drop
      @event = load_tournament
      # Once it is over the final places stand: a player who left then would lose theirs at the next reopening.
      return redirect_to(roster_path(@event), alert: t("flash.alert.event_finished")) if @event.finished?

      participant = load_event_participant(@event)
      Registrations::Drop.call(participant: participant, by: current_user,
                               reason: params[:reason] == "no_show" ? "no_show" : "drop")
      redirect_to roster_path(@event), notice: t("flash.notice.participant_dropped", name: participant.name)
    end

    def promote
      @event = load_tournament
      participant = load_event_participant(@event)
      return redirect_to roster_path(@event), alert: t("flash.alert.registration_closed") unless @event.adds_players?

      @event.promote_from_waitlist!(participant)
      return redirect_to roster_path(@event), alert: t("flash.alert.registration_closed") unless participant.enrolled?

      redirect_to roster_path(@event),
                  notice: late_notice(@event) || t("flash.notice.participant_promoted", name: participant.name)
    end

    # Adds the first N of the waiting list at once (the number field above the list).
    def promote_next
      @event = load_tournament
      return redirect_to roster_path(@event), alert: t("flash.alert.registration_closed") if @event.points_locked?

      # Each promotion clears and writes that player's own notices (EventParticipant#promote!): the work, not an N+1.
      added = Prosopite.pause { @event.promote_next_from_waitlist!(params[:count].to_i) }
      redirect_to roster_path(@event), notice: t("flash.notice.waitlist_promoted_many", count: added)
    end

    # Offers a waiting player the place instead of adding them outright: they accept or decline on the event page.
    def invite
      @event = load_tournament
      participant = load_event_participant(@event)
      unless participant.waitlisted? && participant.player.user_id && !@event.points_locked?
        return redirect_to roster_path(@event), alert: t("flash.alert.registration_closed")
      end

      participant.offer_place!
      redirect_to roster_path(@event), notice: t("flash.notice.waitlist_invite_sent", name: participant.name)
    end

    def destroy; end

    private

    # Undo Drop: a player taken off the waiting list by mistake goes back to their place in it.
    def undo_drop
      Registrations::UndoDrop.call(participant: @event_participant)
      key = "drop_undone#{'_waitlist' if @event_participant.waitlisted?}"
      key = "drop_undone_outside_cut" if outside_the_cut?
      redirect_to roster_path(@event), notice: t("flash.notice.#{key}", name: @event_participant.name,
                                                                        position: @event_participant.waitlist_position)
    end

    # The cut's tables are out and the player is at none of them.
    def outside_the_cut?
      round = @event.reload.rounds.max_by(&:number)
      @event.single_elimination? && round.published? && !@event_participant.seated_in?(round)
    end

    # Adds one player per pasted line, all or none: a refused name comes back in the dialog with its reason. A line that
    # ends in an @handle (the list of names writes it) is that account, any other a guest.
    def create_list
      event = @event_participant.event
      @names = params[:names].to_s
      names = @names.lines.map(&:squish).compact_blank.uniq { |line| line_handle(line) || line }
      refused = list_refusal(event, names) || add_guests(event, names)
      added = t("flash.notice.players_added", count: names.size)
      return redirect_to(roster_path(event), notice: late_notice || added) unless refused

      @event_participant.errors.add(:base, refused)
      @late_tables = Tournaments::LateSeat.tables(event)
      render :new, status: :unprocessable_entity, layout: modal_layout
    end

    def list_refusal(_event, names)
      return t("organizer.roster.add.list_empty") if names.empty?

      t("organizer.roster.add.list_too_long", limit: LIST_LIMIT) if names.size > LIST_LIMIT
    end

    # nil when every guest was saved; otherwise nothing is saved and the first refusal is returned.
    def add_guests(event, names)
      terms = event_participant_params[:accepted_terms]
      refused = last = nil
      # One name check per guest (EventParticipant#guest_name_free) is the work, not an N+1.
      Prosopite.pause
      event.with_lock do
        next refused = t("flash.alert.registration_closed") unless event.adds_players?

        names.each do |name|
          guest = listed_entry(event, name, terms)
          next (last = guest) if guest.errors.empty? && guest.save

          refused = "#{name}: #{guest.errors.full_messages.to_sentence}"
          raise ActiveRecord::Rollback
        end
        last&.rebuild_round
      end
      refused
    ensure
      Prosopite.resume
    end

    def listed_entry(event, line, terms)
      entry = EventParticipant.new(event: event, player_name: line, accepted_terms: terms)
      return entry unless (handle = line_handle(line))

      user = User.where(anonymized_at: nil).where.not(visibility: "private").find_by(handle: handle)
      entry.assign_attributes(player: user&.player, added_by_organizer: true)
      entry.errors.add(:base, t("organizer.roster.add.no_handle", handle: "@#{handle}")) unless entry.player
      entry
    end

    def line_handle(line) = line[/(?:\A|\s)@([\w-]+)\z/, 1]&.downcase

    # A row of the list of names (people_picker_controller.js).
    def player_row(player_id:, in_event:, user:, invited:, **row)
      again = !in_event && invited.include?(user.id)
      note = in_event ? t("organizer.roster.add.in_event") : (t("people.invited") if again)
      helpers.person_row(user, id: player_id, note: note)
        .merge(player_id: player_id, in_event: in_event, open: again, **row)
    end

    # The "by name" tab adds only a player picked from the list; a typed name alone would be a guest. The list never
    # offers a private profile, so an id of one did not come from it.
    def picked_by_name?
      return true if @event_participant.player_id.blank? ? @mode != "name" : offered_by_name?

      @event_participant.errors.add(:base, t("organizer.roster.add.pick_one"))
      false
    end

    def offered_by_name?
      user = @event_participant.player&.user
      user.present? && user.anonymized_at.nil? && (user.visibility != "private" || email_typed?)
    end

    # The swiss may have started since the page was read.
    def saved_in_turn?
      event = @event_participant.event
      event.with_lock do
        next @event_participant.save && (@event_participant.rebuild_round || true) if event.adds_players?

        @event_participant.errors.add(:base, t("flash.alert.registration_closed"))
        false
      end
    end

    # With the table chosen in the dialog, seated there at once; taken meanwhile, they play from round 2.
    def added_notice
      name = @event_participant.name
      if params[:pod_id].present?
        return seated_notice(@event_participant, Tournaments::LateSeat.call(participant: @event_participant,
                                                                            pod_id: params[:pod_id], by: current_user))
      end

      late_notice || t("flash.notice.participant_added", name: name)
    rescue Tournaments::LateSeat::Refused
      round = @event_participant.event.late_round
      round ? t("flash.notice.late_player_not_seated", round: round) : t("flash.notice.participant_added", name: name)
    end

    # The tables of round 1 a player of the roster may still be seated at, worked out once for the page.
    def late_tables_for(participant, event)
      @late_tables ||= Tournaments::LateSeat.tables(event)
      return [] if @late_tables.empty? || !participant.enrolled?

      @placed_ids ||= Tournaments::LateSeat.placed_ids(event)
      @placed_ids.include?(participant.id) ? [] : @late_tables
    end

    def seated_notice(participant, pod)
      t("flash.notice.late_player_seated", name: participant.name, table: pod.number)
    end

    # Added after the start: the round they play first.
    def late_notice(event = @event_participant.event)
      round = event.late_round if event.points_locked?
      t("flash.notice.late_player_added", round: round) if round
    end

    # The organizer typed their e-mail: the player is told, and one with no account until now how to get into it
    # (2026-12-25).
    def tell_by_mail
      return if @event_participant.event.hidden_from_public? # a draft: told once it opens (Events::TellAddedJob)

      InvitationsMailer.added(@event_participant, new_account: @event_participant.account_made?).deliver_later
    end

    def picked_without_email? = @event_participant.player_id.present? && !email_typed?

    # Whether an account was there or was made for it (EventParticipant#reporting_email stays the same).
    def email_given_by_staff? = @event_participant.player_email.present? && !picked_without_email?

    # The "by e-mail" tab with an account picked from its list: the organizer typed that account's whole e-mail.
    def email_typed?
      email = @event_participant.player&.user&.email_address
      email.present? && email.casecmp?(@event_participant.player_email.to_s.strip)
    end

    # Add by e-mail makes an account for an address that has none, so it needs a real address and, then, a name (without
    # them the only answer was "Player must exist"); an empty address would become a nameless guest.
    def email_given?
      return true unless params[:mode] == "email"

      problem = email_problem(@event_participant.player_email.to_s.strip)
      @event_participant.errors.add(:base, t("organizer.roster.add.#{problem}")) if problem
      problem.nil?
    end

    def email_problem(email)
      return "email_needed" if email.empty?
      return if User.exists?(email_address: email)
      return "email_wrong" unless email.match?(URI::MailTo::EMAIL_REGEXP)

      "name_needed" if @event_participant.player_name.blank?
    end

    def desk_update(attributes)
      @event = load_tournament
      saved =
        @event.with_lock do # the start may have just left this player out
          participant = load_event_participant(@event)
          next false if attributes[:checked_in] && participant.dropped?

          participant.update!(attributes)
        end
      return redirect_to(roster_path(@event), alert: t("flash.alert.not_allowed")) unless saved

      redirect_to roster_path(@event), notice: t("flash.notice.update_successful")
    end

    # Back to the roster as the organizer was reading it: the same filter, search and page.
    def roster_path(event)
      [:organizer, event, :event_participants, { layout: "application", **roster_view }]
    end

    def roster_view
      query = URI.parse(request.referer.to_s).query
      Rack::Utils.parse_query(query).slice("status", "query", "page").compact_blank.symbolize_keys
    rescue URI::InvalidURIError
      {}
    end

    # Every participant with what the roster rows read (standings, infractions) preloaded.
    def roster_participants(event)
      participants = EventParticipant.standings_for(event)
      ActiveRecord::Associations::Preloader.new(records: participants, associations: { player: :infractions }).call
      participants
    end

    # The standings with a rank each (the public order, Feeds::Standings.ranked); the waitlist is not
    # ranked and follows in waitlist order.
    def ranked_participants(event)
      participants = roster_participants(event)
      ranked = Feeds::Standings.ranked(event, participants)
      ranked.each.with_index(1) { |p, rank| p.rank = rank }
      ranked + left_in_round_one(event, participants - ranked) +
        participants.select(&:waitlisted?).sort_by { |p| p.waitlist_position.to_i }
    end

    # Registered players with no place yet: they dropped before their first round closed. Only the roster lists them.
    def left_in_round_one(event, unranked)
      return [] unless params[:layout] == "application"

      unranked.select { |p| !p.waitlisted? && registered_ids(event).include?(p.id) }
    end

    def roster_counts(event)
      participants = event.event_participants.to_a
      counts = STATUSES.index_with { |status| participants.count { |p| p.roster_status?(status) } }.symbolize_keys
      counts.merge(enrolled: registered_ids(event).size, not_checked_in: counts[:enrolled] - counts[:checked_in])
    end

    # The registered players, as every page counts them: who drops during the tournament stays one.
    def registered_ids(event) = @registered_ids ||= EventParticipant.counted.where(event_id: event.id).ids.to_set

    def filter_by_status(participants)
      desk = DESK_FILTERS[params[:status]]
      return participants.select { |p| p.enrolled? && desk.call(p) } if desk
      return participants.select { |p| registered_ids(@event).include?(p.id) } if params[:status] == "enrolled"
      return participants unless STATUSES.include?(params[:status])

      participants.select { |p| p.roster_status?(params[:status]) }
    end

    def load_tournament
      within_reach(Tournament).with_attached_cover.find(path_tournament_id)
    end

    def load_event_participant(tournament)
      tournament.event_participants.find(params[:id])
    end

    # Scorekeepers only check players in and mark them paid.
    # A Moxfield link typed by the staff is imported in the background straight onto the registration (no My decks
    # entry: the player may be a guest); Moxfield::ImportJob keeps to the shared rate.
    def import_staff_deck(participant)
      return unless Moxfield.enabled? && participant.saved_change_to_decklist? && participant.moxfield_id

      Moxfield::ImportJob.enqueue(participant, :event)
    end

    # Who an entry belongs to is set when it is made, never changed afterwards.
    def update_params
      return event_participant_params.slice(*SCOREKEEPER_ATTRIBUTES) if staff_role == "scorekeeper"

      event_participant_params.except(:player_id, :player_email, :player_name)
    end

    def event_participant_params
      params.expect(event_participant: [
                      :dropped, :checked_in, :paid, :player_id, :player_email, :player_name, :decklist,
                      :accepted_terms, { commanders: [] }
                    ])
    end
  end
end
