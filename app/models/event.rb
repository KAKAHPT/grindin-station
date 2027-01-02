# frozen_string_literal: true

class Event < ApplicationRecord # rubocop:disable Metrics/ClassLength
  include EventLink
  include EventTimes
  include PictureLimits
  include EventJudges
  include EventProxies

  belongs_to :circuit, optional: true
  belongs_to :event_organizer
  has_many :rounds, dependent: :destroy
  has_many :event_participants, dependent: :destroy
  has_many :saved_events, dependent: :delete_all
  has_many :infractions, dependent: :destroy
  has_many :rooms, dependent: :destroy
  has_many :pods, through: :rounds
  has_many :event_staff, class_name: "EventStaff", dependent: :destroy
  # Organizations organizing it with its owner (EventCollaboration, 2026-12-21).
  has_many :event_collaborations, dependent: :destroy
  has_many :event_invitations, dependent: :destroy
  # The circuit whose final this tournament is (Circuit#final_event), if any.
  has_one :final_circuit, class_name: "Circuit", foreign_key: :final_event_id, inverse_of: :final_event,
                          dependent: :nullify
  has_many :judge_calls, dependent: :destroy
  has_many :judge_call_mutes, dependent: :destroy
  has_many :event_messages, dependent: :destroy
  has_many :judge_notes, dependent: :delete_all
  has_many :deck_checks, dependent: :delete_all
  has_many :judge_marks, dependent: :delete_all
  has_many :standings_snapshots, dependent: :delete_all
  has_many :posts, dependent: :destroy
  has_many :circuit_requests, dependent: :destroy
  has_many :euro_entries, class_name: "Euro::Event", dependent: :destroy
  has_many :road_tickets, -> { order(:number) }, dependent: :delete_all, inverse_of: :event

  PREFERRED_POD_SIZE = 4
  SMALLER_POD_SIZE = 3

  FORMATS = %w[multiplayer one_v_one].freeze
  # The multiplayer formats; commander is cEDH.
  POD_FORMATS = %w[commander bracket_4 bracket_3 bracket_2 bracket_1 casual].freeze
  # The Magic game format: a multiplayer event has one of the pods', a 1v1 one of the others.
  GAME_FORMATS = (POD_FORMATS + %w[standard pioneer modern legacy vintage pauper]).freeze
  # The play pool used wherever events are filtered or rated, one per format: "multiplayer" is cEDH's.
  POD_PLAYS = ["multiplayer", *POD_FORMATS.drop(1)].freeze
  PLAYS = (POD_PLAYS + (GAME_FORMATS - POD_FORMATS)).freeze
  # Who decides whether finished events show decklists (2026-12-09): each player (share_decklists) or, for events
  # finished before Moxfield decks, the organizer's show_decklists switch.
  DECKLIST_RULES = %w[player organizer].freeze
  PAIRING_MODES = %w[swiss power random].freeze
  UNEVEN_FIELDS = %w[pods_of_three byes].freeze
  MATCH_GAMES = [1, 3].freeze
  # Admin-only tier (M13 D16): invitational points = ranking points x multiplier; never shown publicly.
  TIERS = %w[none bronze silver gold platinum].freeze
  TIER_MULTIPLIERS = { "none" => 0, "bronze" => 1, "silver" => 1.5, "gold" => 2, "platinum" => 3 }.freeze
  # MTR match points for 1v1 events (win/draw/loss/bye); multiplayer keeps the column defaults.
  ONE_V_ONE_POINTS = { points_win: 3, points_draw: 1, points_loss: 0, points_bye: 3 }.freeze
  POINT_ATTRIBUTES = %i[points_win points_draw points_loss points_bye].freeze
  UNLOCKED_POINTS_STATES = %w[draft registration_open registration_closed].freeze
  RESULT_CONFIRMATIONS = %w[none one all].freeze
  TOP_CUT_TIMEOUT_RULES = %w[highest_seed_advances replay].freeze
  # A draft or canceled event exists only for its staff: hidden from public pages.
  HIDDEN_STATES = %w[draft canceled].freeze
  # States in which a Road qualifier past its last day is not "gone by": finished here, or still being played.
  ROAD_OPEN_STATES = %w[finished swiss single_elimination].freeze
  COVER_TYPES = %w[image/jpeg image/png image/webp].freeze
  COVER_MAX_SIZE = 4.megabytes

  scope :for_organizer, ->(organizer) { where(event_organizer: organizer) }
  # Events the user owns (through their EventOrganizer) or works as staff.
  scope :staffed_by, lambda { |user|
    staffed = where(id: EventStaff.where(user_id: user.id).select(:event_id))
    user.event_organizer ? for_organizer(user.event_organizer).or(staffed) : staffed
  }
  # On Tournament or League: state is their enum (the names do not cast on Event itself).
  # A suspended organizer's events stay public only once finished (the players' history).
  scope :visible, -> { where.not(state: HIDDEN_STATES).not_suspended }
  scope :not_suspended, lambda {
    where("events.state = ? OR events.event_organizer_id NOT IN (?)", Tournament.states.fetch("finished"),
          EventOrganizer.suspended.select(:id))
  }
  # Not unlisted (2026-12-17): unlisted events stay out of every public list; their page and results do not.
  scope :listed, -> { where(unlisted: false).shown }
  # Not kept off the site by an admin, itself or its organizer (people trying the software). What
  # adds events up for others (rankings, metagame, circuits, profiles, the feed) reads this one.
  scope :shown, lambda {
    where(hidden_by_admin: false).where.not(event_organizer_id: EventOrganizer.hidden_by_admin.select(:id))
  }
  # A circuit kept off the site still lists and counts its own events, on its page opened by link.
  scope :shown_in, ->(circuit) { circuit.event_organizer&.hidden_by_admin? ? all : shown }
  scope :listed_in, ->(circuit) { where(unlisted: false).shown_in(circuit) }
  # The events an organizer account created or accepted to organize with their owner (EventCollaboration).
  scope :organized_by, lambda { |organizer_ids|
    together = EventCollaboration.accepted.where(event_organizer_id: organizer_ids).select(:event_id)
    where(event_organizer_id: organizer_ids).or(where(id: together))
  }
  # .visible for tournaments and leagues in one query: both state enums map the hidden states to the same integers, so
  # Event filters them by value.
  scope :visible_of_both, lambda {
    not_suspended.where(type: Features.on?(:leagues) ? %w[Tournament League] : %w[Tournament])
      .where.not(state: Tournament.states.values_at(*HIDDEN_STATES))
  }
  # What other sites may show of an organizer's (the API, the box to paste): their own and those they organize with
  # another one, as /events lists them.
  scope :public_of, ->(organizer) { listed.visible_of_both.organized_by(organizer.id) }
  # Asked to be featured by the organizer, still waiting for a site admin's word.
  scope :featured_waiting, -> { where(featured_requested: true, featured: false) }
  scope :upcoming, -> { where(start_time: Time.current..) }
  # Being played: a tournament's swiss or cut, a league from its start to its cut (both enums share the numbers).
  BEING_PLAYED = %w[swiss single_elimination play closing closed finals].freeze
  # Past and not (every list, see #over?): finished, or its end gone by, unless it is being played (it ran late, a
  # league waits for its cut) or its date is still to be announced (the stored one is an estimate). Draft and
  # canceled events are not told apart here: start from a visible scope.
  OVER = <<~SQL.squish.freeze
    (events.state = :finished OR
     (events.end_time < :now AND NOT events.date_tba AND events.state NOT IN (:playing)))
  SQL
  scope :over, -> { where(OVER, over_values) }
  scope :not_over, -> { where("NOT #{OVER}", over_values) }
  scope :for_player, ->(player) { joins(:event_participants).where(event_participants: { player: player }) }
  scope :with_play, lambda { |play|
    if play == "multiplayer" then where(format: "multiplayer").where.not(game_format: POD_PLAYS)
    else where(format: play.in?(POD_PLAYS) ? "multiplayer" : "one_v_one", game_format: play)
    end
  }
  # The multiplayer events of the formats that count for the metagame or the leaderboards (FormatCounts).
  scope :counting_for, lambda { |list|
    where(format: "multiplayer").where.not(game_format: POD_PLAYS - FormatCounts.plays(list))
  }

  enum :currency, EventOrganizer::CURRENCIES

  # A new event's price is in its country's money until the organizer picks another.
  def self.currency_for(country) = { "BR" => "real", "US" => "dollar" }.fetch(country.to_s.upcase, "euro")

  has_one_attached :cover

  normalizes :country, with: ->(country) { country.strip.upcase.presence }

  with_options presence: true do
    validates :state, :name, :slug, :start_time, :end_time
  end

  validates :points_win, numericality: { only_integer: true, greater_than_or_equal_to: 1 }
  validates :points_draw, :points_loss, :points_bye, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validate :points_locked_after_start, on: :update
  validate :valid_transition, on: :update, if: :will_save_change_to_state?
  validates :format, inclusion: { in: FORMATS }
  validates :decklist_rule, inclusion: { in: DECKLIST_RULES }
  validates :player_names, inclusion: { in: PlayerNames::MODES }
  validates :game_format, inclusion: { in: GAME_FORMATS }
  validate :one_v_one_game_format, if: :one_v_one?
  validates :match_games, inclusion: { in: MATCH_GAMES }
  validates :pairing_mode, inclusion: { in: PAIRING_MODES }
  validates :uneven_field, inclusion: { in: UNEVEN_FIELDS }
  validates :tier, inclusion: { in: TIERS }
  validates :country, format: { with: /\A[A-Z]{2}\z/ }, allow_nil: true
  # A country that exists, checked when it changes ("PO" was saved for Portugal: the /events filter missed the event).
  validates :country, inclusion: { in: ->(_) { country_codes } }, allow_nil: true,
                      if: :will_save_change_to_country?
  validate :format_locked_after_creation, on: :update
  validates :result_confirmation, inclusion: { in: RESULT_CONFIRMATIONS }
  validates :top_cut_timeout_rule, inclusion: { in: TOP_CUT_TIMEOUT_RULES }
  # Below what the column holds.
  validates :confirmation_timeout_minutes, numericality: { only_integer: true, greater_than_or_equal_to: 1,
                                                           less_than: 2**31 }
  validates :check_in_opens_hours_before, numericality: { only_integer: true, greater_than_or_equal_to: 0,
                                                          less_than: 2**31 }

  validates :slug, uniqueness: true
  validate :circuit_of_the_same_organizer, if: :will_save_change_to_circuit_id?
  validate :cover_type_and_size
  limits_pixels_of :cover
  validates :road_ticket_count, numericality: { only_integer: true, in: 1..999 }, allow_nil: true
  validate :player_limits_in_order, if: :player_limits_changed?
  validate :road_qualifier_rules, if: lambda {
    will_save_change_to_road_ticket_count? ||
      (will_save_change_to_game_format? && road_ticket_count &&
        ((!road_excluded && Features.on?(:road)) || road_tickets.exists?))
  }
  validate :euro_circuit_is_cedh, if: -> { persisted? && will_save_change_to_game_format? && !cedh? }
  validate :dates_in_order, if: -> { start_time && end_time && (start_time_changed? || end_time_changed?) }
  validate :opens_before_the_end, if: -> { registration_opens_at && end_time }
  # Points not given for a new 1v1 event start at the MTR values instead of the multiplayer defaults.
  after_initialize :apply_one_v_one_points, if: :new_record?
  before_validation :populate_slug, if: -> { slug.blank? }
  before_validation { self.pairing_mode = "swiss" if one_v_one? } # 1v1 never pairs by mode (spec M8 §1)
  before_validation { self.uneven_field = "pods_of_three" if one_v_one? } # 1v1 pairs 2-player pods only
  before_validation { self.game_format = "commander" if multiplayer? && !game_format.in?(POD_FORMATS) }
  # The country filter on /events (M13 D12): a new event starts in its organizer's country.
  # Featured is the admins' call; an organizer who withdraws the request takes the event out of Featured too.
  before_save { self.featured = false if featured_requested_changed? && !featured_requested }
  # No longer a qualifier: its deadline and Grindin's marks go, so marking it again starts afresh (final review).
  before_save :clear_road_marks, if: -> { road_ticket_count.nil? && road_ticket_count_changed? }
  # (Not from a profile with an old code that does not exist: the organizer could not save the event.)
  before_validation(on: :create) do
    self.country = event_organizer&.user&.country.presence_in(self.class.country_codes) if country.blank?
  end

  before_save :leave_the_old_place, if: -> { will_save_change_to_address? || will_save_change_to_country? }
  after_update :perform_state_based_actions, if: -> { state_previously_changed? }
  after_update :fill_from_waitlist!, if: -> { saved_change_to_participants_range? }
  after_save :geocode_address, if: -> { saved_change_to_address? || (saved_change_to_country? && address.present?) }
  after_commit :rebuild_circuit_standings, if: -> { saved_change_to_circuit_id? && try(:finished?) }
  # Its results leave one format's leaderboards for another's.
  after_update_commit -> { Rankings::RebuildJob.schedule! },
                      if: -> { saved_change_to_game_format? && state.to_s == "finished" }
  # Picking a Discord choice for Player names fetches the players' current Discord names at once (PlayerNames).
  after_commit -> { Discord::RefreshNamesJob.perform_later },
               if: -> { saved_change_to_player_names? && player_names != "name" }
  # Saved events (2026-12-09): a tournament's date to be announced now set.
  after_update_commit :notify_savers
  after_update_commit -> { StreamKit.event_changed(id) },
                      if: -> { saved_change_to_state? || saved_change_to_hide_standings_until_finished? }
  # The people who follow its organizer hear of it once, when it first opens to everyone (Follows::NewEvent).
  after_update_commit -> { Events::TellAddedJob.perform_later(self) },
                      if: -> { saved_change_to_state? && state_before_last_save == "draft" && !hidden_from_public? }
  # So do the people who saved its circuit, once in each circuit (Circuits::NewEvent).
  after_save_commit -> { Follows::NewEventJob.perform_later(self) },
                    if: -> { (followers_told_at.nil? && open_to_everyone?) || Circuits::NewEvent.news?(self) }

  # read_attribute: a record loaded against a schema without the column (or a stale schema cache) would otherwise
  # fall through to Kernel#format and raise "too few arguments".
  # No entry fee: nothing about payment is shown on the roster.
  # The organizations that accepted to organize it with its owner, in the order they accepted, leaving out a
  # suspended one or one whose person was removed, and, on an event the site shows, one an admin keeps off it.
  def collaborating_organizers
    scope = kept_off_site? ? EventOrganizer : EventOrganizer.where(hidden_by_admin: false)
    scope.joins(:user, :event_collaborations)
      .where(event_collaborations: { event_id: id, state: "accepted" })
      .where(suspended_at: nil, users: { anonymized_at: nil })
      .order("event_collaborations.responded_at")
  end

  # The formats a list can be narrowed to: without the 1v1 ones while that module is off.
  def self.plays_on = Features.on?(:one_v_one) ? PLAYS : POD_PLAYS

  # Every country the pickers offer (config/locales/countries.*.yml).
  def self.country_codes = I18n.t("profiles.countries", locale: :en).keys.map(&:to_s)

  # payment_on_site: there is a fee, paid at the venue, and its amount is not shown.
  def free? = !payment_on_site && price.to_d.zero?

  def one_v_one? = self[:format] == "one_v_one"

  def multiplayer? = self[:format] == "multiplayer"

  # "multiplayer" for cEDH, else the game format ("bracket_3", "casual", "legacy", ...): one of PLAYS.
  def play = one_v_one? || game_format.in?(POD_PLAYS) ? game_format : "multiplayer"

  def cedh? = play == "multiplayer"

  # M14: the public standings (page, modal, standings feed) wait for the end when the organizer asks.
  def standings_hidden? = hide_standings_until_finished && !finished? && state.to_s != "canceled"

  def swiss_pairing? = pairing_mode == "swiss"

  def power_pairing? = pairing_mode == "power"

  def random_pairing? = pairing_mode == "random"

  def pods_of_three? = uneven_field == "pods_of_three"

  def byes? = uneven_field == "byes"

  # Locked in the state being saved or the one it leaves, so a state change cannot unlock them.
  # Off the public site: a draft, a canceled event, or an unfinished one whose organizer is suspended.
  def hidden_from_public?
    state.in?(HIDDEN_STATES) || (!finished? && event_organizer&.suspended?)
  end

  # Road to Euro: a multiplayer tournament its organizer marked with a number of tickets.
  def road_qualifier? = road_ticket_count.present? && is_a?(Tournament) && cedh?

  # On the Road's public page and marks: a qualifier still shown on the site and not taken off by an admin.
  def road_listed? = road_qualifier? && !road_excluded && !state.to_s.in?(HIDDEN_STATES)

  def road_tickets_left = [road_ticket_count.to_i - road_tickets.size, 0].max

  # The day after which a qualifier not finished on the site waits for its holders by hand; none while TBA.
  def road_last_day = date_tba ? nil : (end_time || start_time)&.to_date

  # Over for the Road: finished, or its last day gone by without being run here. A swiss or a top cut still being
  # played after midnight of its last day is not over (final review, 2026-12-16).
  def road_over? = state.to_s == "finished" || road_gone_by?

  # Its last day has passed (the site's day, as the Road's queries count it), it is not finished and nothing of it is
  # being played on the site.
  def road_gone_by?
    last = end_time || start_time
    !state.to_s.in?(ROAD_OPEN_STATES) && !date_tba && last.present? && last < Time.zone_default.now.beginning_of_day
  end

  # By invitation: only an invited account registers itself (the organizer still adds anyone from the roster). An
  # invitation the player answered "I can't go" to no longer counts.
  def invited?(user)
    user.present? && event_invitations.standing.exists?(user_id: user.id)
  end

  # Players can sign themselves up (Registrations::Enroll): registration open, its opening time, if any, reached and
  # the event not over by its dates.
  def accepts_registrations? = registration_open? && !opening_later? && !registration_over?

  # Left in Registration open by its organizer past its end: the pages say closed and nobody signs up (2026-12-22).
  def registration_over? = registration_open? && !date_tba && end_time.present? && end_time.past?

  # Registration open with an opening time still to come (2026-12-17): the pages say when it opens, nobody
  # registers before it, and from that moment the same check lets people in (no job, no change of state).
  def registration_waiting? = registration_open? && opening_later?

  # On the public lists with registration open (or opening at its time) to anyone, not only to the invited.
  def open_to_everyone? = registration_open? && !off_lists? && !invitation_only && !over?

  # In no public list: the organizer's choice (unlisted) or a site admin's.
  def off_lists? = unlisted || kept_off_site?
  def kept_off_site? = hidden_by_admin || event_organizer&.hidden_by_admin? || false

  def opening_later? = registration_opens_at.present? && registration_opens_at.future?

  def points_locked?
    UNLOCKED_POINTS_STATES.exclude?(state) || (persisted? && UNLOCKED_POINTS_STATES.exclude?(state_was))
  end

  # M16: players check themselves in from `check_in_opens_at` until the swiss starts, when the organizer allows it.
  def check_in_opens_at
    start_time - check_in_opens_hours_before.hours if start_time && !date_tba
  end

  def check_in_open?
    self_check_in_enabled && check_in_opens_at.present? && !points_locked? && Time.current >= check_in_opens_at
  end

  # Tournament says when (late players).
  def takes_late_players? = false

  # The desk may add players: before the start, or a late one.
  def adds_players? = !points_locked? || takes_late_players?

  # The state machine: Tournament adapts it for a 1v1 with no swiss.
  def transitions
    self.class::TRANSITIONS
  end

  def being_played? = state.in?(BEING_PLAYED)

  # The scope's rule on one event.
  def over?
    finished? || (end_time.present? && end_time.past? && !date_tba && !being_played?)
  end

  def self.over_values
    { finished: Tournament.states.fetch("finished"), now: Time.current,
      playing: League.states.slice(*BEING_PLAYED).values }
  end

  # How many players the event has (EventParticipant.counted); a list loads them in one query (.load_players_counts).
  attr_writer :players_count

  def players_count
    @players_count ||=
      if event_participants.loaded? && event_participants.none? { |entry| entry.dropped? && !entry.counted? }
        event_participants.count(&:counted?)
      else
        EventParticipant.counted.where(event_id: id).count
      end
  end

  def self.load_players_counts(events)
    counts = EventParticipant.counts(events.map(&:id))
    events.each { |event| event.players_count = counts.fetch(event.id, 0) }
  end

  # Registered players who have not dropped and are off the waitlist (from the loaded association when there is one).
  def playing_participants_count
    event_participants.loaded? ? event_participants.count(&:enrolled?) : event_participants.enrolled.count
  end

  # A finite maximum reached by the enrolled players; enrolled is passed when the count is already known.
  def sold_out?(enrolled = playing_participants_count)
    maximum_participants.finite? && enrolled >= maximum_participants
  end

  # Nothing once the event started or the player is off the line (given and accepted at once, a page left open).
  def promote_from_waitlist!(participant)
    with_lock do
      next unless adds_players? && participant.reload.playing? && participant.waitlisted?

      participant.promote!
      renumber_waitlist!
      participant.rebuild_round
    end
  end

  # The first `count` of the waiting list join the event at once, in line order; the rest close up (2026-12-09). Returns
  # how many were added.
  def promote_next_from_waitlist!(count)
    with_lock do
      next 0 if points_locked? # started meanwhile

      promoted = event_participants.waitlist.first([count.to_i, 0].max)
      promoted.each(&:promote!)
      renumber_waitlist!
      promoted.size
    end
  end

  # Whatever freed places (someone left, the limit went up or away): the first in line take every free one, in order,
  # and the positions close up. None while the event holds as many players as its limit or more (the limit was
  # lowered, players were added past it), nor once the swiss started. The caller holds the event's lock; inside the
  # save that changed the limit the row is held already.
  def fill_from_waitlist!
    line = event_participants.waitlist.to_a
    free = fills_places? && line.any? ? places_left.clamp(0, line.size) : 0
    # Each promotion clears and writes that player's own notices: the work, not an N+1.
    Prosopite.pause { line.first(free).each(&:promote!) } if free.positive?
    renumber_waitlist!
  end

  # Free places pass to the waiting list on their own until the start.
  def fills_places? = !points_locked?

  # Free places right now, counted in the database (never from a loaded list); infinite without a limit.
  def places_left = maximum_participants - event_participants.enrolled.count

  # Puts a player back on the waiting list, ahead of whoever signed up after them (the line follows the sign-ups; the
  # number they had means nothing once others left it or came in).
  def return_to_waitlist!(participant)
    line = event_participants.waitlist.where.not(id: participant.id).to_a
    line.insert(line.index { |entry| entry.created_at > participant.created_at } || line.size, participant)
    line.each.with_index(1) { |entry, place| entry.update!(waitlisted: true, waitlist_position: place) }
  end

  # Closes the gaps in the waitlist positions: 1, 2, 3...
  def renumber_waitlist!
    event_participants.waitlist.each.with_index(1) do |participant, position|
      participant.update!(waitlist_position: position) unless participant.waitlist_position == position
    end
  end

  # The latest published round's number (nil before round 1 is published); the ticket lists set it for a whole
  # page in one query (Event.load_latest_published_round_numbers).
  attr_writer :latest_published_round_number

  def latest_published_round_number
    return @latest_published_round_number if defined?(@latest_published_round_number)

    @latest_published_round_number = rounds.published.maximum(:number)
  end

  def self.load_latest_published_round_numbers(events)
    numbers = Round.published.where(event_id: events.map(&:id)).group(:event_id).maximum(:number)
    events.each { |event| event.latest_published_round_number = numbers[event.id] }
  end

  def available_states
    return self.class.states.slice(:draft) if new_record?

    self.class.states.slice(*(self.class::TRANSITIONS[state] - [state.to_sym]))
  end

  # A new address is nowhere on the map until it is found; one given with its place keeps it.
  def leave_the_old_place
    self.location = nil unless will_save_change_to_location?
    self.location_looked_at = nil
  end

  def geocode_address
    Events::GeocodeJob.perform_later(self)
  end

  def latitude=(latitude)
    self.location = RGeo::Geographic
      .spherical_factory(srid: 4326)
      .point(longitude, latitude)
  end

  def longitude=(longitude)
    self.location = RGeo::Geographic
      .spherical_factory(srid: 4326)
      .point(longitude, latitude)
  end

  def latitude
    location&.y || 0
  end

  def longitude
    location&.x || 0
  end

  def minimum_participants=(num_players)
    self.participants_range = (num_players.presence || 0).to_i..maximum_participants
  end

  # Blank or 0: no limit.
  def maximum_participants=(num_players)
    self.participants_range = minimum_participants..(num_players.presence&.to_i&.nonzero?)
  end

  def minimum_participants
    participants_range&.begin || 0
  end

  # Postgres stores int4range canonically as [min, max + 1), so a read-back range excludes its end.
  def maximum_participants
    range_end = participants_range&.end
    return Float::INFINITY if range_end.nil? || range_end == Float::INFINITY

    participants_range.exclude_end? ? range_end - 1 : range_end
  end

  def rounds_info
    # Default fallback: single standard round
    { rounds: [{ swiss_round: :standard }], top: nil }
  end

  def number_of_swiss_rounds
    rounds.where(type: "SwissRound").count
  end

  def number_of_single_elimination_rounds
    rounds.where(type: "SingleEliminationRound").count
  end

  def self.reset_counters
    find_each do |event|
      event.reset_counters if event.respond_to?(:reset_counters)
    end
  end

  def reset_counters
    # Manually update counter caches that fixtures don't properly set
    update_columns(
      rounds_count: rounds.count,
      event_participants_count: event_participants.count
    )
    touch
  end

  # Set once from the name (never on rename, so links and QR codes keep working); "weekly-2", "weekly-3"
  # for the next events of the same name.
  def populate_slug
    return if name.blank?

    base = EventLink.tidy(name).presence || "event"
    base = "event-#{base}" if base.match?(EventLink::CODE)
    taken = slugs_starting_with(base)
    self.slug = taken.include?(base) ? (2..).lazy.map { |n| "#{base}-#{n}" }.find { |s| taken.exclude?(s) } : base
  end

  private

  def notify_savers
    return unless is_a?(Tournament) && saved_change_to_date_tba == [true, false]

    SavedEvents::Notify.call(self, "saved_date_announced")
  end

  # Every address in use, now or before (EventLink), by another event; this event's own old ones are free to it.
  def slugs_starting_with(base)
    (slugs_like(Event.where.not(id: id), base) + slugs_like(EventOldSlug.where.not(event_id: id), base)).to_set
  end

  def slugs_like(scope, base)
    scope.where(slug: base).or(scope.where("slug LIKE ?", "#{Event.sanitize_sql_like(base)}-%")).pluck(:slug)
  end

  # A finished event that joins or leaves a circuit changes both circuits' standings.
  def rebuild_circuit_standings
    Circuit.where(id: saved_change_to_circuit_id.compact).find_each do |circuit|
      Circuits::RebuildStandings.call(circuit)
    end
  end

  # An organizer puts their events in their own circuits; another organizer's only through an approved request
  # (CircuitRequest#approve!).
  def circuit_of_the_same_organizer
    return if circuit.nil? || circuit.event_organizer_id == event_organizer_id
    return if persisted? && circuit_requests.exists?(circuit: circuit, status: "approved")

    errors.add(:circuit, :other_organizer)
  end

  def cover_type_and_size
    return unless cover.attached?

    errors.add(:cover, :content_type) unless COVER_TYPES.include?(cover.blob.content_type)
    errors.add(:cover, :too_big) if cover.blob.byte_size > COVER_MAX_SIZE
  end

  def valid_transition
    return if transitions[state_was]&.include?(state.to_sym)

    errors.add(:state, :invalid_transition, from: state_was, to: state)
  end

  def points_locked_after_start
    return unless points_locked?

    # The match length goes with the points: results already scored would not fit another best-of.
    [*POINT_ATTRIBUTES, :match_games].each do |attribute|
      errors.add(attribute, :locked) if attribute_changed?(attribute)
    end
  end

  def apply_one_v_one_points
    return unless one_v_one?

    # Not *_changed?: a value given explicitly that equals the column (multiplayer) default, such as
    # points_win: 7, is not "changed", yet the organiser chose it and it must not become the 1v1 value.
    ONE_V_ONE_POINTS.each do |attribute, value|
      self[attribute] = value unless attribute_came_from_user?(attribute.to_s)
    end
  end

  # The format is chosen at creation only (spec §1).
  def format_locked_after_creation
    errors.add(:format, :locked) if format_changed?
  end

  # A Road to Euro qualifier is a multiplayer tournament, and its count never goes under the tickets given.
  def road_qualifier_rules
    if road_ticket_count.present? && !(is_a?(Tournament) && cedh?)
      errors.add(:road_ticket_count, :not_multiplayer)
    elsif new_record?
      nil
    elsif road_ticket_count.to_i < (given = road_tickets.count)
      errors.add(:road_ticket_count, :below_given, count: given)
    end
  end

  # Its tickets are for the cEDH championship.
  def euro_circuit_is_cedh
    errors.add(:game_format, :in_euro) if euro_entries.live.any?
  end

  # A mistyped year (0026, 20266) or an end before the start.
  def dates_in_order
    { start_time: start_time, end_time: end_time }.each do |field, time|
      errors.add(field, :invalid) unless time.year.between?(2000, 2100)
    end
    errors.add(:end_time, :before_start) if end_time < start_time
  end

  # The numbers, not the range: the database gives 0..8 back as 0...9, which looked changed at every save.
  def player_limits_changed? = limits_in(participants_range) != limits_in(participants_range_in_database)

  def limits_in(range)
    last = range&.end
    last = nil if last == Float::INFINITY
    [range&.begin || 0, last && range.exclude_end? ? last - 1 : last]
  end

  # The database keeps the two limits as one range, which it refuses upside down.
  def player_limits_in_order
    limits = [minimum_participants, (maximum_participants if maximum_participants.finite?)].compact
    return errors.add(:base, :player_limits_order) if limits.size == 2 && limits.first > limits.last

    errors.add(:base, :player_limits_size) unless limits.all? { |limit| limit.between?(0, 9999) }
  end

  # Registration opens before the event is over (2026-12-17).
  def opens_before_the_end
    errors.add(:registration_opens_at, :after_end) if registration_opens_at >= end_time
  end

  # A 1v1 event names a 1v1 format, never one of the pods'.
  def one_v_one_game_format
    errors.add(:game_format, :one_v_one) if game_format.in?(POD_FORMATS)
  end

  def clear_road_marks
    self.road_due_at = self.road_notified_at = self.road_auto_given_at = nil
    self.road_passed_over_ids = []
  end
end
