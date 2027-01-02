# frozen_string_literal: true

# The tournament representation of a player
class EventParticipant < ApplicationRecord
  include DeckCopy

  belongs_to :event, counter_cache: true
  belongs_to :player

  # Scoring reads current results only; superseded rows (corrections to closed rounds) are audit.
  # In-app notices about this entry (waiting list, a place opened): gone with the entry.
  has_many :notifications, as: :subject, dependent: :destroy
  # The judges' notes and deck checks about this entry (Judge Center, 2026-12-12): gone with the entry.
  has_many :judge_notes, dependent: :delete_all
  has_many :deck_checks, dependent: :delete_all
  has_many :results, -> { publishable.current }, dependent: nil, inverse_of: :event_participant
  # In one statement, as Round#all_results.
  has_many :all_results, class_name: "Result", dependent: :delete_all, inverse_of: :event_participant
  has_many :seatings, -> { publishable }, dependent: :destroy
  has_many :pods, -> { publishable }, through: :seatings
  has_many(
    :opponents,
    lambda { |event_participant|
      where.not(event_participants: { id: event_participant.id })
      .where(
        <<~SQL.squish
          pods.id not in (
            select pods.id
            from pods
            inner join rounds on pods.round_id = rounds.id
            where rounds.type = 'SingleEliminationRound'
          )
        SQL
      )
    }, class_name: "EventParticipant", through: :pods, source: :event_participants
  )

  DROP_REASONS = %w[drop no_show disqualified].freeze

  scope :playing, -> { where(dropped: false) }
  # Playing and holding a place: counted against the cap and paired.
  scope :enrolled, -> { playing.where(waitlisted: false) }
  # In a tournament already: a seat at one of its tables, or a bye.
  PLAYED = <<~SQL.squish
    EXISTS (SELECT 1 FROM events WHERE events.id = event_participants.event_id AND events.type = 'Tournament') AND (
    EXISTS (SELECT 1 FROM seatings JOIN pods ON pods.id = seatings.pod_id JOIN rounds ON rounds.id = pods.round_id
            WHERE seatings.event_participant_id = event_participants.id
              AND rounds.type IN ('SwissRound', 'SingleEliminationRound'))
    OR EXISTS (SELECT 1 FROM results JOIN rounds ON rounds.id = results.round_id
               WHERE results.event_participant_id = event_participants.id AND results.type = 'Advance'
                 AND rounds.type IN ('SwissRound', 'SingleEliminationRound')))
  SQL
  # The players an event has, for every page that says how many (2026-12-22): never the waiting list, nor a
  # no-show. Whoever drops once the tournament is being played still counts; in a league, once it is finished.
  scope :counted, lambda {
    where(waitlisted: false)
      .where("event_participants.dropped = FALSE OR event_participants.final_position IS NOT NULL OR (#{PLAYED})")
  }
  scope :waitlist, -> { playing.where(waitlisted: true).order(:waitlist_position) }
  scope :not_eliminated, lambda {
    where(
      <<~SQL.squish
        not exists (
          select 1
          from results
          where results.event_participant_id = event_participants.id
            and results.type = 'Eliminated'
            and results.superseded_by_id is null
        )
      SQL
    )
  }

  attribute :rank, :integer
  attribute :player_email, :string
  attribute :player_name, :string
  attribute :accepted_terms, :boolean, default: false
  validates :player_id, uniqueness: { scope: :event_id, message: :taken_in_event }, allow_nil: true
  validates :drop_reason, inclusion: { in: DROP_REASONS }, allow_nil: true
  # A decklist is a Moxfield deck link, nothing else (2026-12-06); checked only when it changes, so entries
  # from before the rule (other sites, commander names) keep working. Stored as https:// and the deck's own
  # address, without what a shared link carries after it.
  MOXFIELD_DECK = %r{\A(?:https?://)?((?:www\.)?moxfield\.com/decks/[A-Za-z0-9_-]{1,64})/?(?:\?\S*)?\z}i
  normalizes :decklist, with: ->(text) { (deck = text.strip[MOXFIELD_DECK, 1]) ? "https://#{deck}" : text.strip.presence }
  validates :decklist, format: { with: MOXFIELD_DECK, message: :moxfield }, allow_blank: true,
                       if: :will_save_change_to_decklist?
  validate :commanders_in_the_list
  # Accessibility: the table this player keeps through the Swiss rounds (Tournaments::FixedTables); one player per
  # table.
  validates :fixed_table, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true,
                          uniqueness: { scope: :event_id }
  validate on: :create do
    errors.add(:accepted_terms, :not_ticked) unless accepted_terms?
  end

  before_validation on: :create do
    if player_email.present? && player.blank?
      user =
        User.find_or_create_by(email_address: player_email) do |u|
          u.name = player_name.to_s.first(User::NAME_MAX)
          u.password = SecureRandom.hex(8)
        end

      @account_made = user.previously_new_record?
      self.player = user.player
    end
  end

  # Added by hand with no e-mail: a guest player, named after the form or "Manual player N".
  before_validation on: :create do
    self.player = Player.new(key: "guest-#{SecureRandom.hex(6)}", guest_name: guest_name_or_default) if guest?
  end

  validate :guest_name_free, on: :create
  # A judge never plays the event they judge (2026-12-09); checked when the entry is made, so an old overlap
  # never blocks a running event.
  validate :not_judging_this_event, on: :create

  # A league's player starts with the league's starting points (the column default is 1000).
  before_create { self.league_score = event.starting_points if event.is_a?(League) && event.play_mode_open_tables? }

  # The name the event shows (its Player names setting, PlayerNames); real_name is the account's own, for exports and
  # anything outside the event.
  def name = PlayerNames.label(self)
  def real_name = player.name

  # The e-mail the staff may read on exports and the printed sheet: of a player who signed up, or whose e-mail the
  # organizer typed. None for one the organizer only picked by name: they never gave it to this event.
  def reporting_email = added_by_organizer? ? nil : player.reporting_email

  # Added by an e-mail that had no account: the site made one with this entry.
  def account_made? = @account_made == true

  # Names the next manual player in this event ("Manual player 1", 2, ...).
  def self.manual_name(event)
    n = event.event_participants.joins(:player).where(players: { user_id: nil }).count + 1
    I18n.t("event_participants.manual_player", n: n)
  end

  before_save :reset_rank_score_cache, if: -> { league_score_previously_changed? }
  before_save :stamp_check_in, if: -> { checked_in_changed? }
  before_save :stamp_drop, if: -> { dropped_changed? }
  after_update :rebuild_round, if: -> { dropped_previously_changed? }
  after_commit :move_old_round_pages, on: %i[create update], if: -> { @round_made_again }
  # Saved events: a registration that counts may leave few places (SavedEvents::FewSeatsJob).
  after_commit :check_few_seats, on: %i[create update]

  def initialize(attributes = nil)
    clear_standings_cache
    super
  end

  def number_of_infractions
    player.infractions.count { |p| p.event_id == event_id }
  end

  def playing?
    !dropped
  end

  def enrolled?
    playing? && !waitlisted?
  end

  # Without asking the database: who dropped from a tournament still being played is missing (Event#players_count).
  def counted? = !waitlisted? && (playing? || final_position.present?)

  # { event id => its players } (#counted) for a list of events, in one query.
  def self.counts(event_ids) = counted.where(event_id: event_ids).group(:event_id).count

  # Kept from opening or joining league tables until suspended_until (Leagues::Suspend).
  def suspended?(at = Time.current)
    suspended_until.present? && suspended_until > at
  end

  # The event requires a decklist and this entry has none yet: check-in waits for it (it was
  # asked for at registration, before the deck box moved after it).
  def check_in_needs_deck? = event.decklist_required && decklist.blank?

  # Check-in is open in this tournament and the player has not checked in (the check-in prompt).
  def check_in_waiting?(on = event) = on.is_a?(Tournament) && enrolled? && !checked_in? && on.check_in_open?

  # Ids of those entries knocked out (a standing Eliminated), in one query.
  def self.knocked_out_ids(ids)
    Result.where(event_participant_id: ids, type: "Eliminated", superseded_by_id: nil)
      .distinct.pluck(:event_participant_id).to_set
  end

  # Knocked out: an Eliminated result that still stands (missed the cut or lost a cut table).
  def eliminated?
    all_results.exists?(type: "Eliminated", superseded_by_id: nil)
  end

  # "My table" is for a player still in a running event (2026-12-10): not on the waiting list, not dropped,
  # not knocked out, and the event not finished. The button shows only then, and only then does the page open.
  # In the cut a reported winner knocks the others out at once: until their table's round closes the page stays open, or
  # nobody could contest the result or call a judge there.
  def my_table_open?
    enrolled? && !event.finished? && (!eliminated? || at_open_cut_table?)
  end

  def at_open_cut_table?
    Seating.joins(pod: :round).exists?(event_participant_id: id, rounds: { type: "SingleEliminationRound",
                                                                           published: true, finished_at: nil })
  end

  # In the top cut: seated at one of its tables, or through a cut round with a bye.
  def reached_cut? = @standings ? @standings.reached_cut?(id) : self.class.cut_ids(event_id).include?(id)

  # Dropped out of the running before the cut: placed after everyone who stayed. A player who reached the cut keeps
  # the place they won there, also when they press Drop after losing their table; a disqualified one keeps nothing.
  def left_the_ranking? = dropped? && (drop_reason == "disqualified" || !reached_cut?)

  # Through this round without a table; a late player has neither (they play from the next one).
  def bye_in?(round) = Advance.current.exists?(round: round, event_participant: self)

  # Left before finishing a single round (a no-show, a late withdrawal): not part of the standings.
  def withdrew_unplayed?
    dropped? && results.empty?
  end

  # Has a row in the standings and a final position.
  def ranked?
    !waitlisted? && !withdrew_unplayed?
  end

  # Roster filter states: enrolled, checked_in, waitlisted, dropped.
  def roster_status?(status)
    case status
    when "enrolled" then enrolled?
    when "checked_in" then enrolled? && checked_in?
    when "waitlisted" then playing? && waitlisted?
    when "dropped" then dropped?
    end
  end

  # Takes a place off the waitlist (the caller renumbers the rest) and tells the player: the waiting-list notice
  # gives way to "a place opened".
  def promote!
    update!(waitlisted: false, waitlist_position: nil, waitlist_invite: nil)
    notifications.where(kind: %w[waitlisted waitlist_invited]).destroy_all
    Notify.create_for([player.user_id], kind: "waitlist_promoted", subject: self)
  end

  # The organizer offers this waiting player a place: a notification and an e-mail; the answer is the player's
  # (accept → promote!, decline → decline_place!). Offering again sends both again.
  def offer_place!
    update!(waitlist_invite: "sent")
    notifications.where(kind: "waitlist_invited").destroy_all
    Notify.create_for([player.user_id], kind: "waitlist_invited", subject: self)
    InvitationsMailer.waitlist_place(self).deliver_later
  end

  # The player says no: they keep their spot on the waiting list and the organizer sees "Declined".
  def decline_place!
    update!(waitlist_invite: "declined")
    notifications.where(kind: "waitlist_invited").destroy_all
  end

  def place_offered? = waitlisted? && waitlist_invite == "sent"

  # The commander is picked from the official list (CommanderCard), never free text: one card, or two for partners,
  # kept as their real names joined with " / ". A name that is not in the list is refused.
  def commanders=(names)
    picked = Array(names).map { |name| name.to_s.squish }.compact_blank.first(2)
    cards = CommanderCard.canonicals(picked)
    @unknown_commander = (picked[cards.index(nil)] if cards.include?(nil))
    self.commander = cards.uniq.join(" / ").presence unless @unknown_commander
  end

  def commanders = commander.to_s.split(" / ")

  def commanders_in_the_list
    errors.add(:commander, :not_in_list, name: @unknown_commander) if @unknown_commander
  end

  # The commander shown on public pages, profiles and feeds: the Commander field. Entries from before that field
  # (2026-12-06) had the commander typed in the decklist field: that text still counts, never a web address, so a
  # decklist link never goes public before the event allows it.
  def commander_text
    return commander if commander.present?

    text = decklist.to_s.strip
    text unless text.empty? || text.match?(%r{\A(https?://|www\.|[a-z0-9-]+\.[a-z]{2,}(/|\z))}i)
  end

  # The decklist field as a web address the staff can open (roster, Judge Center): http(s) only, "https://" added to
  # a bare "moxfield.com/…"; nil for commander names or anything else, so no other scheme ever becomes a link.
  def decklist_url
    text = decklist.to_s.strip
    return if text.empty? || text.match?(/\s/) || !text.match?(%r{\A(https?://|www\.|[a-z0-9-]+\.[a-z]{2,}(/|\z))}i)

    url = text.match?(%r{\Ahttps?://}i) ? text : "https://#{text}"
    url if URI.parse(url).is_a?(URI::HTTP)
  rescue URI::InvalidURIError
    nil
  end

  # Times this participant sat at each position 1..5 in swiss rounds that are finished or published.
  # Byes have no seating, so they never count.
  def seat_counts
    return @standings.seat_counts(id) if @standings

    self.class.seat_counts_for(event, participant_ids: [id]).fetch(id) { self.class.empty_seat_counts }
  end

  # { participant id => { position => times } } for the whole event (or the given participants) in one query.
  # Empty for 1v1 events: their seats are random and never shown.
  def self.seat_counts_for(event, participant_ids: nil)
    return {} if event.one_v_one?

    scope = Seating.joins(pod: :round).where(rounds: { event_id: event.id, type: "SwissRound" })
      .where("rounds.finished_at IS NOT NULL OR rounds.published = TRUE")
    scope = scope.where(event_participant_id: participant_ids) if participant_ids
    scope.group(:event_participant_id, :order).count.each_with_object({}) do |((participant_id, position), times), all|
      (all[participant_id] ||= empty_seat_counts)[position] = times
    end
  end

  def self.empty_seat_counts = (1..5).index_with(0)

  # Swiss rounds played in a pod of 3.
  def small_pod_count
    return @standings.small_pod_counts(id) if @standings

    self.class.small_pod_counts_for(event, participant_ids: [id]).fetch(id, 0)
  end

  # Swiss rounds short of a full pod: byes plus pods of 3. The fewest gets the next bye.
  def short_count = number_of_byes + small_pod_count

  # { participant id => swiss rounds in a pod of 3 } for the whole event (or the given participants) in one query.
  def self.small_pod_counts_for(event, participant_ids: nil)
    scope = Seating.joins(pod: :round).where(rounds: { event_id: event.id, type: "SwissRound" }, pods: { size: 3 })
    scope = scope.where(event_participant_id: participant_ids) if participant_ids
    scope.group(:event_participant_id).count
  end

  # Ids of the entries that played an event's cut: seated in it, or advanced through a cut round without a table (the
  # top seeds of a cut of 10, 13 or 40). As Rankings::Contributions.
  def self.cut_ids(event_id)
    cut = { rounds: { event_id: event_id, type: Metagame::CUT_ROUNDS } }
    seated = Seating.joins(pod: :round).where(cut).distinct.pluck(:event_participant_id)
    (seated + Advance.current.joins(:round).where(cut).distinct.pluck(:event_participant_id)).to_set
  end

  # The event's participants loaded for the standings: players, current results with their rounds,
  # seat counts and swiss tables come in a fixed number of queries, whatever the field size.
  # avatars: also load the players' pictures (the public standings table shows them).
  def self.standings_for(event, avatars: false)
    user = avatars ? { user: WhoHelper::AVATAR } : :user
    participants = event.event_participants.includes(:event, player: user, results: :round).to_a
    standings = Standings.new(event, participants)
    participants.each { |participant| participant.standings = standings }
  end

  # Shared by the participants of one standings load (see .standings_for).
  class Standings
    def initialize(event, participants)
      @event = event
      @by_id = participants.index_by(&:id)
      @seat_counts = EventParticipant.seat_counts_for(event)
      index_tables(event)
    end

    def seat_counts(id) = @seat_counts.fetch(id) { EventParticipant.empty_seat_counts }

    # Loaded on first use, in one query for the whole field.
    def small_pod_counts(id) = (@small_pod_counts ||= EventParticipant.small_pod_counts_for(@event)).fetch(id, 0)

    # Asked only for the dropped players: loaded on first use, in one query for the whole field.
    def reached_cut?(id) = (@cut_ids ||= EventParticipant.cut_ids(@event.id)).include?(id)

    # Loaded on first use, in one query for the whole field.
    def movement(id) = (@movements ||= StandingsSnapshot.movements_for(@event))[id]

    # One entry per shared closed non-cut table, like EventParticipant#opponents.
    def opponents(id)
      @tables[id].flat_map { |pod_id, _| @members[pod_id] - [id] }.filter_map { |other| @by_id[other] }
    end

    # Distinct players seated with the participant at the tables of the given rounds.
    def table_mates(id, round_ids)
      @tables[id].select { |_, round_id| round_ids.include?(round_id) }
        .flat_map { |pod_id, _| @members[pod_id] - [id] }.uniq.size
    end

    private

    def index_tables(event)
      @tables = Hash.new { |hash, key| hash[key] = [] } # participant id => [[pod id, round id], ...]
      @members = Hash.new { |hash, key| hash[key] = [] } # pod id => [participant id, ...]
      swiss_seatings(event).each do |pod_id, round_id, participant_id|
        @tables[participant_id] << [pod_id, round_id]
        @members[pod_id] << participant_id
      end
    end

    def swiss_seatings(event)
      Seating.joins(pod: :round).where(rounds: { event_id: event.id }).where.not(rounds: { finished_at: nil })
        .where.not(rounds: { type: "SingleEliminationRound" }).pluck(:pod_id, "pods.round_id", :event_participant_id)
    end
  end

  attr_writer :standings

  # Places moved between the two latest closed swiss rounds (positive = up); nil before round 2 closes,
  # once the swiss is over, or for someone missing from either snapshot.
  def movement_since_last_round
    @standings ? @standings.movement(id) : StandingsSnapshot.movements_for(event)[id]
  end

  # Advance results in single-elimination rounds (byes into the next cut round).
  # Settled games of a league (not its cut).
  def league_games
    results.count { |result| result.round.is_play_round? }
  end

  def number_of_advancements
    results.count { |result| result.is_a?(Advance) && result.round.is_a?(SingleEliminationRound) }
  end

  # Advance results in swiss rounds: a bye, worth event.points_bye.
  def number_of_byes
    results.count { |result| result.is_a?(Advance) && result.round.is_a?(SwissRound) }
  end

  def number_of_draws
    results.count { |result| result.is_a?(Draw) }
  end

  def number_of_wins
    results.count { |result| result.is_a?(Win) }
  end

  def number_of_losses
    results.count { |result| result.is_a?(Loss) && !result.round.is_a?(SingleEliminationRound) }
  end

  # Share of real games won: wins / (wins + losses + draws). Byes (Advance) count in neither; nil before any game.
  def win_rate
    games = number_of_wins + number_of_losses + number_of_draws
    games.zero? ? nil : number_of_wins.fdiv(games)
  end

  def match_points # rubocop:disable Metrics/AbcSize -- one term per result type
    @match_points ||= (number_of_draws * event.points_draw) +
                      (number_of_wins * event.points_win) +
                      (number_of_losses * event.points_loss) +
                      (number_of_byes * event.points_bye)
  end

  # Swiss rounds the player got points from: games plus byes (a bye is worth a round). 1v1 counts only
  # swiss penalties, so a penalty in the cut cannot move the swiss seed the bracket is built from.
  def number_of_rounds_played
    losses = event.one_v_one? ? number_of_swiss_losses : number_of_losses
    number_of_wins + number_of_draws + losses + number_of_byes
  end

  # Penalty is a Loss subclass, so this is every loss row (penalties included) of a swiss round.
  def number_of_swiss_losses
    results.count { |result| result.is_a?(Loss) && result.round.is_a?(SwissRound) }
  end

  # Average over swiss pairings (byes and the top cut excluded) of each opponent's points out of
  # their maximum, each term floored at a draw. 0.0 without opponents.
  def opponents_win_rate # rubocop:disable Metrics/AbcSize
    @opponents_win_rate ||=
      begin
        floor = event.points_draw.to_f / event.points_win
        rates =
          opponent_records.map do |opponent|
            rounds = opponent.number_of_rounds_played
            rounds.zero? ? floor : [opponent.match_points / (rounds * event.points_win).to_f, floor].max
          end
        rates.empty? ? 0.0 : rates.sum / rates.size
      end
  end

  # MTR floor for every 1v1 win rate.
  RATE_FLOOR = 0.33

  # 1v1: match points out of the maximum for the rounds played (byes count), floored at 0.33.
  def match_win_rate
    @match_win_rate ||=
      begin
        rounds = number_of_rounds_played
        rounds.zero? ? RATE_FLOOR : [match_points.fdiv(rounds * event.points_win), RATE_FLOOR].max
      end
  end

  # 1v1: game points (3/1/0) out of 3 per game played over the swiss rounds; floored at 0.33. A bye counts
  # 2-0 through its own row (the pairer writes the Advance with games_won: 2).
  def game_win_rate
    @game_win_rate ||=
      begin
        swiss = results.select { |result| result.round.is_a?(SwissRound) }
        points = swiss.sum(&:game_points)
        played = swiss.sum { |result| result.games.sum }
        played.zero? ? RATE_FLOOR : [points.fdiv(3 * played), RATE_FLOOR].max
      end
  end

  # 1v1: average of the opponents' floored match win rates (byes excluded); 0.33 without opponents.
  def opponents_match_win_rate
    @opponents_match_win_rate ||= average_rate(opponent_records, :match_win_rate)
  end

  # 1v1: average of the opponents' floored game win rates (byes excluded); 0.33 without opponents.
  def opponents_game_win_rate
    @opponents_game_win_rate ||= average_rate(opponent_records, :game_win_rate)
  end

  # Distinct players at the swiss tables this participant won.
  def opponents_beaten
    @opponents_beaten ||=
      begin
        won_round_ids = results.select do |result|
          result.is_a?(Win) && result.round.is_a?(SwissRound)
        end.map(&:round_id)
        @standings ? @standings.table_mates(id, won_round_ids) : beaten_at(won_round_ids)
      end
  end

  # Distinct players faced in swiss rounds.
  def unique_opponents
    @unique_opponents ||= @standings ? opponent_records.map(&:id).uniq.size : opponents.distinct.count
  end

  # #opponents, from the shared standings load when there is one.
  # League: the average win rate of the players met at its tables, one term per shared game; nil before the
  # first game.
  def league_opponents_win_rate
    rates = opponent_records.filter_map(&:win_rate)
    rates.sum / rates.size unless rates.empty?
  end

  def opponent_records
    @standings ? @standings.opponents(id) : opponents
  end

  # Last tiebreaker: a fixed draw per participant, reproducible from the event's seed.
  def tiebreak_salt
    Digest::MD5.hexdigest("#{event.seed}-#{id}").to_i(16) % 10_000
  end

  # Points, then opponents' win rate, then opponents beaten, then unique opponents, then the seeded salt.
  # Top cut advancements outrank everything.
  def rank_score # rubocop:disable Metrics/AbcSize,Metrics/MethodLength -- one term per tiebreaker
    @rank_score ||=
      if event.is_a?(League)
        league_score.to_f
      elsif event.one_v_one?
        one_v_one_score
      else
        (number_of_advancements * (10**18)) +
          (match_points * (10**13)) +
          ((opponents_win_rate * 10_000).round * (10**8)) +
          (opponents_beaten * (10**6)) +
          (unique_opponents * (10**4)) +
          tiebreak_salt
      end
  end

  # 1v1 rank score without the top cut advancements: the swiss seed the bracket was built from.
  def one_v_one_seed_score # rubocop:disable Metrics/AbcSize -- one term per tiebreaker
    (match_points * (10**17)) +
      ((opponents_match_win_rate * 10_000).round * (10**12)) + ((game_win_rate * 10_000).round * (10**8)) +
      ((opponents_game_win_rate * 10_000).round * (10**4)) + tiebreak_salt
  end

  # The readable tiebreakers, for the standings views.
  def standing_columns
    if event.one_v_one?
      return { points: match_points, omw: opponents_match_win_rate, gw: game_win_rate,
               ogw: opponents_game_win_rate }
    end

    { points: match_points, owr: opponents_win_rate, beaten: opponents_beaten,
      unique: unique_opponents, seats: seat_counts }
  end

  def reload(*)
    clear_standings_cache
    @standings = nil
    super
  end

  def seated_in?(round) = round.pods.any? { |pod| pod.seatings.any? { |seat| seat.event_participant_id == id } }

  # The round drawn and not out yet is drawn again: a player left, came back or arrived late.
  def rebuild_round
    latest = event.rounds.max_by(&:number)
    return unless event.is_a?(Tournament) && latest && !latest.published && drawn_again?(latest)

    @round_made_again = latest.id
    remove_round(latest)
    job = event.swiss? ? Tournaments::StartSwissRoundJob : Tournaments::StartSingleEliminationRoundJob
    job.perform_now(event.reload)
  end

  private

  # A cut round only for a disqualification, given or taken back, or a drop taken back that had left the player out of
  # the place they won: whoever drops once it is drawn keeps the seat, and nobody else's return moves a table.
  def drawn_again?(round)
    return event.swiss? unless event.single_elimination?

    [drop_reason, drop_reason_previously_was].include?("disqualified") || (!dropped && left_out_of?(round))
  end

  def left_out_of?(round) # rubocop:disable Metrics/AbcSize -- in it, through the last cut round, or by rank
    return false if round.results.any? { |result| result.event_participant_id == id } || seated_in?(round)

    cut_rounds_played = round.number - event.number_of_swiss_rounds - 1
    return number_of_advancements >= cut_rounds_played if cut_rounds_played.positive?

    Tournaments::PlayerSorter.new(round).sorted_players.first(event.rounds_info[:top][:players]).include?(self)
  end

  # Its tables' seats in one query.
  def remove_round(round)
    ActiveRecord::Associations::Preloader.new(records: round.pods.to_a, associations: :seatings).call
    round.destroy
  end

  # The staff pages open on the round that is gone go to the one there is now.
  def move_old_round_pages
    LiveBroadcasts.refresh_round(@round_made_again)
    @round_made_again = nil
  end

  def check_few_seats
    return if dropped? || waitlisted?
    return unless previously_new_record? || saved_change_to_waitlisted? || saved_change_to_dropped?
    return unless event.saved_events.exists?

    SavedEvents::FewSeatsJob.perform_later(event)
  end

  def not_judging_this_event
    user_id = player&.user_id
    return if user_id.nil? || event_id.nil?

    errors.add(:base, :judge_of_event) if EventStaff.judges.exists?(event_id: event_id, user_id: user_id)
  end

  def guest?
    player.blank? && player_email.blank? && event.present?
  end

  def guest_name_or_default
    player_name.to_s.squish.first(User::NAME_MAX).presence || self.class.manual_name(event)
  end

  # Players without an account can only be told apart by name, so it must be unique in the event.
  def guest_name_free
    return unless event && player&.guest_name.present?

    names = event.event_participants.includes(player: :user).map { |p| normalized(p.real_name) }
    errors.add(:base, :guest_name_taken) if names.include?(normalized(real_name))
  end

  def normalized(value) = value.to_s.squish.downcase

  # Advancements outrank the seed score (points, OMW, GW, OGW, then the salt).
  def one_v_one_score = (number_of_advancements * (10**21)) + one_v_one_seed_score

  def average_rate(records, rate)
    return RATE_FLOOR if records.empty?

    records.sum(&rate).fdiv(records.size)
  end

  def beaten_at(round_ids)
    won_pod_ids = pods.where(pods: { round_id: round_ids }).pluck("pods.id")
    Seating.where(pod_id: won_pod_ids).where.not(event_participant_id: id).distinct.count(:event_participant_id)
  end

  def stamp_check_in
    self.checked_in_at = checked_in ? Time.current : nil
  end

  def stamp_drop
    if dropped
      self.dropped_at ||= Time.current
      self.drop_reason ||= "drop"
    else
      self.dropped_at = nil
      self.drop_reason = nil
    end
  end

  def reset_rank_score_cache
    @rank_score = nil
  end

  def clear_standings_cache
    @match_points = nil
    @opponents_win_rate = nil
    @match_win_rate = nil
    @game_win_rate = nil
    @opponents_match_win_rate = nil
    @opponents_game_win_rate = nil
    @opponents_beaten = nil
    @unique_opponents = nil
    @rank_score = nil
  end
end
