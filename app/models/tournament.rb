# frozen_string_literal: true

class Tournament < Event # rubocop:disable Metrics/ClassLength
  # The settings the organizer form edits (New tournament, Settings, the live preview).
  SETTINGS_ATTRIBUTES = %i[
    name state description start_time end_time date_tba minimum_participants maximum_participants prizes address country
    schedule rules price currency payment_on_site cover format match_games game_format points_win points_draw
    points_loss points_bye swiss_rounds_count top_cut_size round_minutes top_cut_round_minutes pairing_mode uneven_field
    self_report_enabled result_confirmation confirmation_timeout_minutes waitlist_enabled decklist_required
    self_check_in_enabled
    check_in_opens_hours_before show_commanders_in_standings show_decklists show_beaten_in_standings
    show_unique_in_standings hide_standings_until_finished top_cut_timeout_rule featured_requested invitation_only
    circuit_id
    judge_center_enabled live_counter_enabled road_ticket_count registration_opens_at unlisted slug player_names
    time_zone show_penalty_history accepting_judges judges_wanted judges_offer
    proxy_friendly proxies proxy_policy
  ].freeze

  # The form has one Format select: cEDH, a bracket or casual is the pods, any other game format is 1v1.
  def self.format_for_game(game_format)
    game_format.in?(POD_FORMATS) ? "multiplayer" : "one_v_one"
  end

  paginates_per 20

  # A new tournament's swiss rounds last 75 minutes (2026-11-29); the column's default of 80 stays for leagues.
  attribute :round_minutes, default: 75

  scope :ongoing, -> { where(state: %i[swiss single_elimination]) }

  # Default points per result; each event keeps its own (events.points_*), editable until the swiss starts.
  POINTS_PER_WIN = 7
  POINTS_PER_LOSS = 0
  POINTS_PER_DRAW = 1
  POINTS_PER_BYE = POINTS_PER_WIN
  # 1v1 cut round names by rounds remaining after this one (finals first); copy in rounds.cut_names.
  ONE_V_ONE_CUT_ROUND_KEYS = %w[finals semifinals quarterfinals round_of_16 round_of_32].freeze

  enum :state, {
    draft: 0,
    registration_open: 1,
    registration_closed: 2,
    swiss: 3,
    single_elimination: 4,
    finished: 5,
    canceled: 6
  }, default: :registration_open

  TRANSITIONS = {
    draft: %i[draft registration_open registration_closed],
    registration_open: %i[registration_open registration_closed canceled],
    registration_closed: %i[registration_closed swiss canceled],
    swiss: %i[single_elimination finished canceled],
    single_elimination: %i[finished canceled],
    finished: [:finished],
    canceled: [:canceled]
  }.with_indifferent_access.freeze

  validates :top_cut_size, inclusion: { in: ->(t) { [0] + Tournaments::TopCut.sizes_for(t.format) } }, allow_nil: true
  # 0 swiss rounds (straight single elimination) only makes sense for 1v1
  # Bounded above: rounds_info and the round pages materialise one entry per swiss round.
  MAX_SWISS_ROUNDS = 20
  # Checked when it changes: an event started with 0 rounds before 2026-12-25 can still be canceled.
  validates :swiss_rounds_count, numericality: { only_integer: true, greater_than_or_equal_to: 1,
                                                 less_than_or_equal_to: MAX_SWISS_ROUNDS }, allow_nil: true,
                                 if: -> { !one_v_one? && will_save_change_to_swiss_rounds_count? }
  validates :swiss_rounds_count, numericality: { only_integer: true, greater_than_or_equal_to: 0,
                                                 less_than_or_equal_to: MAX_SWISS_ROUNDS }, allow_nil: true,
                                 if: :one_v_one?
  # Checked when they change: an event of before with a longer round (9999 for "no limit") goes on to its end.
  %i[round_minutes top_cut_round_minutes].each do |minutes|
    validates minutes, numericality: { only_integer: true, greater_than_or_equal_to: 1, less_than_or_equal_to: 1440 },
                       if: :"will_save_change_to_#{minutes}?"
  end
  STRUCTURE_ATTRIBUTES = %i[swiss_rounds_count top_cut_size round_minutes top_cut_round_minutes pairing_mode
                            uneven_field game_format].freeze

  validate :top_cut_fits_the_field
  validate :swiss_has_rounds, if: -> { will_save_change_to_state? && swiss? }
  validate :enough_players_to_start, on: :update, if: :starting?
  validate :structure_locked_after_start, on: :update
  before_validation :leave_out_no_shows, on: :update, if: :starting?
  before_update :snapshot_structure, if: lambda {
    will_save_change_to_state? && (swiss? || straight_to_single_elimination?)
  }

  # Three players play as many rounds as four: with the 0 suggested for them the event would never end.
  def suggested_structure
    count = playing_participants_count
    count = PREFERRED_POD_SIZE if count == SMALLER_POD_SIZE && !one_v_one?
    Tournaments::Structure.suggested(count, format: format)
  end

  def rounds_info
    total = [swiss_rounds_count || suggested_structure[:swiss_rounds], MAX_SWISS_ROUNDS].min
    cut_size = top_cut_size || suggested_structure[:top_cut_size]
    cut = Tournaments::TopCut.for(cut_size, format: format) if cut_size.positive?

    {
      rounds: (1..total).map { |number| { swiss_round: swiss_round_strategy(number, total) } },
      top: cut && { players: cut.players, pods: cut.stages.pluck(:pods) }
    }
  end

  # Without a top cut there is no single elimination stage to move to.
  def available_states
    top = rounds_info[:top]
    states = top ? super : super.except(:single_elimination)
    return states unless registration_closed? && no_swiss?

    states = states.except(:swiss)
    top ? states.merge(self.class.states.slice(:single_elimination)) : states
  end

  # The multiplayer map; a 1v1 with no swiss rounds goes registration_closed -> single_elimination instead of
  # swiss, and nowhere (but canceled) without a cut either: a swiss of zero rounds would never end.
  def transitions
    return TRANSITIONS unless no_swiss?

    to = TRANSITIONS[:registration_closed] - [:swiss]
    to += [:single_elimination] if top_cut_size_or_suggested.positive?
    TRANSITIONS.merge(registration_closed: to)
  end

  def number_of_swiss_rounds
    rounds_info[:rounds]&.size || 0
  end

  def number_of_single_elimination_rounds
    rounds_info.dig(:top, :pods)&.size || 0
  end

  def single_elimination_round_name(round_number)
    remaining = number_of_swiss_rounds + number_of_single_elimination_rounds - round_number
    return multiplayer_cut_round_name(remaining) unless one_v_one?

    key = ONE_V_ONE_CUT_ROUND_KEYS[remaining]
    I18n.t("rounds.cut_names.#{key}") if key
  end

  # Check-in decides who plays: once anyone is checked in, the enrolled players who are not are left out
  # (dropped as no-shows) when the event starts. An event that never used check-in starts with everyone.
  # Late players (2026-12-25): the desk may still add one while round 2 is not out. They play from the next round
  # to come out, with no points for the one they missed.
  def takes_late_players? = late_round.present?

  # The round a player added now plays first; nil when it is too late, or there is no other round.
  def late_round
    return unless swiss?

    number, published = rounds.reorder(number: :desc).pick(:number, :published)
    return if number.nil? || number > 2
    return number unless published

    2 if number == 1 && number_of_swiss_rounds > 1
  end

  # The top cut for the players there are when it is made (Tournaments::TopCut.that_fits); nil: not one table of three.
  def cut_that_fits
    announced = top_cut_size_or_suggested
    return announced if one_v_one? || announced.zero?

    Tournaments::TopCut.that_fits(announced, players: playing_participants_count)
  end

  # The announced cut, when a smaller one was made in its place.
  attr_reader :cut_was

  # What the start did by itself, for the log: undoing round 1 takes it back (Tournaments::TakeBackStart).
  def start_marks = @start_marks || {}

  # Right before the cut is made on the site. The structure is locked by now, so the size is written past its check. The
  # emergency mode makes the announced cut: the two versions of an event must have the same settings (NoInternet::Played).
  def fit_the_cut!
    size = cut_that_fits
    return if size.nil? || size == top_cut_size_or_suggested

    @cut_was = top_cut_size_or_suggested
    update_columns(top_cut_size: size) # rubocop:disable Rails/SkipsModelValidations
  end

  def no_show_participants
    enrolled = event_participants.select(&:enrolled?)
    enrolled.any?(&:checked_in?) ? enrolled.reject(&:checked_in?) : []
  end

  def ongoing?
    %w[swiss single_elimination].include?(state)
  end

  def perform_state_based_actions
    return unless transitions[state_previously_was.to_sym].include?(state.to_sym)

    case state.to_sym
    when :swiss
      Tournaments::StartSwissRoundJob.perform_now(self)
    when :single_elimination
      Tournaments::StartSingleEliminationRoundJob.perform_now(self)
    when :finished
      Tournaments::FinishTournamentJob.perform_now(self)
    end
  end

  private

  def starting? = will_save_change_to_state? && state_was == "registration_closed" && ongoing?

  # A pod needs three players and a 1v1 match two; once started nobody can be added.
  def enough_players_to_start
    needed = one_v_one? ? 2 : SMALLER_POD_SIZE
    errors.add(:base, :too_few_players, needed: needed) if playing_participants_count < needed
  end

  def leave_out_no_shows
    left_out = no_show_participants
    @start_marks = { left_out: left_out.map(&:id) }
    left_out.each do |participant|
      participant.update!(dropped: true, drop_reason: "no_show")
      Audit.record(:participant_dropped, subject: participant, event: self, participant_id: participant.id,
                                         reason: "no_show")
    end
  end

  # Pods: the last round is "Finals"; the ones before are named by the players still in ("Top 16", "Top 40").
  def multiplayer_cut_round_name(remaining)
    return I18n.t("rounds.cut_names.finals") if remaining.zero?

    cut_size = top_cut_size_or_suggested
    stages = Tournaments::TopCut.stages_for(cut_size, format) if cut_size.positive?
    stage = stages && remaining < stages.size && stages[-(remaining + 1)]
    "Top #{stage[:byes] + (stage[:pods] * 4)}" if stage
  end

  def no_swiss? = one_v_one? && (swiss_rounds_count || suggested_structure[:swiss_rounds]).zero?

  def top_cut_size_or_suggested = top_cut_size || suggested_structure[:top_cut_size]

  def straight_to_single_elimination? = no_swiss? && single_elimination? && state_was == "registration_closed"

  # Power and random pairing go top-down over their order every round; only swiss spreads and forces.
  def swiss_round_strategy(number, total)
    return :standard unless swiss_pairing?

    if number == 2 && total >= 3 then :spread
    elsif number == total && total >= 4 then :forced
    else :standard
    end
  end

  def structure_locked_after_start
    return unless points_locked?

    # Pods play the same way in every multiplayer format, so theirs can be corrected at any time.
    (multiplayer? ? STRUCTURE_ATTRIBUTES - [:game_format] : STRUCTURE_ATTRIBUTES).each do |attribute|
      errors.add(attribute, :locked) if attribute_changed?(attribute)
    end
  end

  # A nil structure follows the player count; freeze it when the swiss starts so drops can't change it mid-event.
  # The seed for fair-seating tie-breaks is drawn at the same moment.
  def snapshot_structure
    suggested = suggested_structure
    @start_marks = start_marks.merge(worked_out: %w[swiss_rounds_count top_cut_size].select { |name| self[name].nil? })
    self.swiss_rounds_count ||= suggested[:swiss_rounds]
    self.top_cut_size ||= suggested[:top_cut_size]
    self.seed ||= SecureRandom.random_number(2**31)
  end

  def top_cut_fits_the_field
    return unless top_cut_size.to_i.positive? && top_cut_checked?
    return unless Tournaments::TopCut.sizes_for(format).include?(top_cut_size)

    participants = playing_participants_count
    return if participants.zero? || Tournaments::TopCut.valid_for?(top_cut_size, players: participants, format: format,
                                                                                 walkovers: no_swiss?)

    errors.add(:top_cut_size, :too_big)
  end

  # A 1v1 with no swiss rounds never starts a swiss (it would never end): it goes straight to the cut.
  def swiss_has_rounds
    errors.add(:state, :no_swiss_rounds) if no_swiss?
  end

  # The cut must fit the playing field while registration is closed and when the swiss starts; once it is
  # running the structure is locked, so later drops must not make the record invalid.
  def top_cut_checked?
    registration_closed? || ((swiss? || straight_to_single_elimination?) && will_save_change_to_state?)
  end
end
