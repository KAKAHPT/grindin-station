# frozen_string_literal: true

# Runs a tournament on a laptop without internet, database or Rails: the site's own pairing, seating, standings and
# result files (offline/site_files.txt) are loaded UNCHANGED over small in-memory stand-ins for ActiveRecord.
# Standard library only, so it runs in ruby.wasm. The page talks to Offline.call (JSON in, JSON out).
#
#   In the browser   NoInternet::Bundle gives this file and the site's as text (Offline::BUNDLE)
#   From disk        ruby --disable-gems offline/engine.rb < calls.jsonl   (one JSON call per line, one answer per line)
#
# WRITTEN AGAIN HERE, because the original is SQL. A change to one of these on the site needs the same change here;
# test/offline/engine_equals_site_test.rb plays both and fails when they part:
#   EventParticipant.standings_for, .seat_counts_for, .small_pod_counts_for, .cut_ids, Standings#swiss_seatings
#   associations and scopes: Round#event_participants (enrolled.not_eliminated), EventParticipant#results
#     (publishable.current), Round#results (current), Round.finished, Result.current, #pods, #seatings, #rounds
#   which callbacks run on a save, and what the organizer's controllers check before an action (Offline::Rules)
# LEFT OUT: 1v1 events, leagues, starting and finishing an event, notices, circuits, rankings, feed, audit, judge calls,
#   and giving or taking back a penalty (Results::LiftPenalty): one a seat has in the copy stays on it.

# No Rails here and one file on purpose: Rails' and the size rules do not fit it.
# rubocop:disable Rails, Metrics, Style/OneClassPerFile, Style/SuperArguments, Naming/PredicateMethod

Encoding.default_external = Encoding::UTF_8 # a laptop's or a bare process's locale may say otherwise

require "json"
require "digest"
require "securerandom"
require "time"

# ---- The ActiveSupport methods the loaded files use, same meaning ----------------------------------------------------
class Object
  def blank? = respond_to?(:empty?) ? empty? : !self
  def present? = !blank?
  def presence = (self if present?)
  def in?(list) = list.include?(self)
end

class String
  def blank? = match?(/\A[[:space:]]*\z/)
  def squish = gsub(/[[:space:]]+/, " ").strip
  def constantize = Object.const_get(self)
end

module Enumerable
  NO_DEFAULT = Object.new.freeze
  def index_with(default = NO_DEFAULT) = to_h { |item| [item, block_given? ? yield(item) : default] }
  def index_by = to_h { |item| [yield(item), item] }
  def pluck(key) = map { |item| item[key] }
  def excluding(*items) = items.flatten(1).then { |out| reject { |item| out.include?(item) } }
  def exclude?(item) = !include?(item)
end

class Array
  def excluding(*items) = self - items.flatten(1)
end

class Hash
  # Read with a symbol or a string (Tournament::TRANSITIONS).
  def with_indifferent_access
    transform_keys(&:to_s).tap do |copy|
      copy.default_proc = ->(hash, key) { hash.fetch(key.to_s) if key.is_a?(Symbol) && hash.key?(key.to_s) }
    end
  end
end

class Integer
  def minutes = self * 60
  def hours = self * 3600
  def megabytes = self * 1024 * 1024
end

# The hour of the action being played, so playing a log again gives the same hours.
def Time.current = Offline.now || now

# ---- In-memory ActiveRecord ------------------------------------------------------------------------------------------
module Offline
  # The shape of copy it understands (NoInternet::Snapshot::VERSION).
  VERSION = 1

  # An action that may not be done now. code: a word the page has a sentence for; details: what the sentence needs.
  class Refused < StandardError
    attr_reader :details

    def initialize(code, **details)
      @details = details
      super(code)
    end
  end

  class << self
    attr_accessor :world, :now
  end

  # The one event being run.
  World =
    Struct.new(:event, :participants, :rounds, :results, :serial) do
      def next_id(kind) = "#{kind}-#{self.serial += 1}"
      def participant(id) = (@participants_by_id ||= participants.to_h { |p| [p.id, p] }).fetch(id)
      def round(id) = rounds.find { |round| round.id == id }
      def results_by(column) = once(column) { results.group_by(&column) }

      # While the block only looks, nothing changes: the same question is answered once (a big event's page).
      def looking
        @answers = {}
        yield
      ensure
        @answers = nil
      end

      def once(question) = @answers ? @answers[question] ||= yield : yield
    end

  # An association or a scope, already loaded.
  class Relation < Array
    def self.of(list, &build) = new(list).tap { |relation| relation.builder = build }
    attr_writer :builder

    def build(**attributes) = @builder.call(attributes).tap { |record| push(record) }
    def loaded? = true
    def reload = self
    def preload(*) = self
    def ids = map(&:id)
    def maximum(key) = map(&key).max
    def pluck(key) = map(&key)

    def where(conditions, *values)
      if conditions.is_a?(String)
        raise ArgumentError, "SQL not known offline: #{conditions}" unless conditions == "number > ?"

        return self.class.new(select { |record| record.number > values.first })
      end
      self.class.new(select { |record| conditions.all? { |key, value| matches?(record.public_send(key), value) } })
    end

    def find_by(conditions) = where(conditions).first

    def exists?(conditions = {})
      conditions.is_a?(Hash) ? where(conditions).any? : any? { |record| record.id == conditions }
    end

    private

    def matches?(actual, wanted) = wanted.is_a?(Array) ? wanted.include?(actual) : actual == wanted
  end

  class Associated
    def loaded? = true
  end

  class Record
    # Class macros of the model files: declarations about the database, the forms and the pages.
    MACROS = %i[belongs_to has_many has_one has_one_attached scope attribute normalizes validates validate with_options
                before_validation before_save before_create before_update after_initialize after_create after_update
                after_save after_commit after_update_commit after_save_commit paginates_per limits_pixels_of].freeze
    MACROS.each { |macro| define_singleton_method(macro) { |*_, **_, &_| nil } }

    class << self
      def primary_abstract_class = nil
      def transaction = yield

      def enum(name, values, **)
        return unless name == :state

        states = values.with_indifferent_access
        define_singleton_method(:states) { states }
        states.each_key { |state| define_method("#{state}?") { self.state == state } }
        # By name, or by its number in the database (states[:swiss]).
        define_method(:state=) { |value| write(:state, states.key(value) || value.to_s) }
      end

      # Columns, with the dirty tracking the files ask about.
      def columns(*names)
        names.each do |name|
          define_method(name) { @attributes[name] }
          define_method("#{name}=") { |value| write(name, value) } unless method_defined?("#{name}=", false)
          define_method("#{name}?") { @attributes[name].present? }
          define_method("#{name}_was") { @saved[name] }
          define_method("#{name}_changed?") { @attributes[name] != @saved[name] }
          define_method("will_save_change_to_#{name}?") { @attributes[name] != @saved[name] }
          define_method("#{name}_previously_was") { @previous[name] }
          define_method("#{name}_previously_changed?") { @attributes[name] != @previous[name] }
        end
      end

      # The database's defaults, for a record made here.
      def defaults(values = nil) = values ? @defaults = values : @defaults || {}

      def create!(type: nil, **attributes)
        klass = type ? type.to_s.constantize : self
        klass.new(attributes).tap(&:save!)
      end
      alias create create!
    end

    def initialize(attributes = nil)
      @attributes = {}
      @saved = {}
      @previous = {}
      self.class.defaults.merge(attributes || {}).each { |name, value| public_send("#{name}=", value) }
    end

    # A record as the copy tells it: nothing changed yet.
    def self.stored(attributes) = new(attributes).tap(&:changes_applied)

    def changes_applied
      @previous = @saved
      @saved = @attributes.dup
    end

    def [](name) = @attributes[name.to_sym]

    def []=(name, value)
      write(name.to_sym, value)
    end

    def write(name, value) = @attributes[name] = value
    def ==(other) = equal?(other) || (other.instance_of?(self.class) && !id.nil? && other.id == id)
    alias eql? ==
    def hash = id ? [self.class, id].hash : super
    def world = Offline.world
    def event = world.event
    def association(_name) = Associated.new
    def transaction = yield
    def with_lock(*) = yield
    def lock!(*) = self
    def reload(*) = self
    def persisted? = !@saved.empty?

    def update!(attributes)
      attributes.each { |name, value| public_send("#{name}=", value) }
      save!
    end
    alias update update!

    # Without callbacks, as in Rails.
    def update_columns(attributes)
      attributes.each { |name, value| public_send("#{name}=", value) if respond_to?("#{name}=") }
      @saved = @attributes.dup
    end

    def save!
      created = @saved.empty?
      before_saving(created)
      self.id ||= world.next_id(self.class.name.downcase)
      changes_applied
      after_saving(created)
      true
    end

    def before_saving(_created) = nil
    def after_saving(_created) = nil
  end
end

ApplicationRecord = Offline::Record

class ApplicationJob
  def self.perform_now(*, **) = new.perform(*, **)
  def self.perform_later(*, **) = nil
end

# ---- What the files name but a laptop never needs --------------------------------------------------------------------
module EventJudges; end
module EventProxies; end
module EventLink; end
module EventTimes; end
module PictureLimits; end
module DeckCopy; end
module EventOrganizer; CURRENCIES = {}.freeze; end
module Metagame; CUT_ROUNDS = %w[SingleEliminationRound LeagueCutRound].freeze; end
module Turbo; def self.current_request_id = nil; end

module ActiveRecord
  def self.after_all_transactions_commit = nil

  module Associations
    class Preloader
      def initialize(**) = nil
      def call = nil
    end
  end
end

# Here it is this computer that has the event.
module NoInternet; def self.refuse_held!(_event) = nil; end
module Audit; def self.record(*, **) = nil; end
# Players' reports waiting for a confirmation stay on the site.
module Results; class Confirm; def self.after_drop(*) = nil; end; end
class JudgeCall; def self.table_gone(*) = nil; end
module Rankings; class RebuildJob; def self.schedule! = nil; end; end

module Standings
  class Snapshot
    def self.call(*) = nil
    def self.refresh(*) = nil
    def self.discard(*) = nil
  end
end

# ---- The site's own files --------------------------------------------------------------------------------------------
module Offline
  # { "models/event" => "class Event ...", ... } in loading order.
  def self.site_files
    return BUNDLE.fetch("files") if const_defined?(:BUNDLE, false)

    root = ENV.fetch("APP_ROOT") { File.expand_path("..", __dir__) }
    File.readlines(File.join(root, "offline/site_files.txt"), chomp: true)
      .to_h { |file| [file, File.read(File.join(root, "app", "#{file}.rb"))] }
  end

  # Ruby text of this site, never anything typed: from its own bundle or its own folder.
  site_files.each { |file, text| eval(text, TOPLEVEL_BINDING, "app/#{file}.rb", 1) } # rubocop:disable Security/Eval
end

class League < Event; end
class LeagueGameRound < Round; end

# ---- Columns, associations, rewritten queries ------------------------------------------------------------------------
class Event
  columns :id, :name, :type, :format, :state, :seed, :points_win, :points_draw, :points_loss, :points_bye,
          :swiss_rounds_count, :top_cut_size, :pairing_mode, :uneven_field, :top_cut_timeout_rule, :round_minutes,
          :top_cut_round_minutes

  def event_participants = world.participants
  # Only places freed before the start go to the waiting list.
  def fill_from_waitlist! = nil
  def rounds = @rounds ||= world.rounds.tap { |list| list.extend(Creates) }

  # rounds.create(type:, number:)
  module Creates
    def create(type:, number:)
      type.new(number: number, published: false).tap do |round|
        push(round)
        round.save!
      end
    end
  end

  # A failed validation refuses the action.
  def errors = Errors.new

  class Errors
    def add(attribute, message, **) = raise(Offline::Refused.new("invalid", field: attribute, problem: message))
  end
end

class Tournament
  # Callbacks, in the order Rails runs them, for the one change of state made here: the cut.
  def before_saving(_created) = (valid_transition if will_save_change_to_state?)
  def after_saving(_created) = (perform_state_based_actions if state_previously_changed?)
end

class Round
  columns :id, :number, :published, :started_at, :finished_at

  def pods = @pods ||= Offline::Relation.of([]) { |attributes| Pod.new(attributes.merge(round: self)) }
  def seatings = Offline::Relation.new(pods.flat_map(&:seatings))
  def all_results = Offline::Relation.new(world.results_by(:round_id).fetch(id, []))
  def results = world.once([:results, id]) { all_results.where(superseded_by_id: nil) }
  def event_participants = Offline::Relation.new(world.participants.select { |p| p.enrolled? && !p.eliminated? })
  def self.finished = Offline::Relation.new(Offline.world.rounds.select(&:finished_at))

  def destroy
    world.results.reject! { |result| result.round_id == id }
    world.rounds.delete(self)
  end
  alias destroy! destroy

  def after_saving(created) = created ? create_pods : round_finished
end

class Pod
  columns :id, :number, :size, :extra_time, :pending_result, :confirmations, :disputed, :review_requested_at
  defaults extra_time: 0, confirmations: {}, disputed: false
  attr_accessor :round

  def initialize(attributes = nil)
    super
    @candidates = []
  end

  def seatings = @seatings ||= Offline::Relation.of([]) { |attributes| Seating.new(attributes.merge(pod: self)) }
  def event_participants = Offline::Relation.new(seatings.map(&:event_participant))
  # A call reaches the site only, and there it ends by itself: none holds a round open here.
  def judge_calls = Offline::Relation.new
  def after_saving(_created) = seatings.each { |seating| seating.save! unless seating.persisted? }
end

class Seating
  columns :id, :order, :assigned_by, :cost, :event_participant_id
  attr_accessor :pod

  def event_participant = world.participant(event_participant_id)

  def event_participant=(participant)
    self.event_participant_id = participant.id
  end
end

class Result
  columns :id, :round_id, :event_participant_id, :superseded_by_id, :recorded_by_user_id,
          :games_won, :games_lost, :games_drawn
  defaults games_won: 0, games_lost: 0, games_drawn: 0
  # The subclasses are other classes: each reads the same defaults.
  def self.defaults(values = nil)
    values ? super : Result.instance_variable_get(:@defaults)
  end

  def self.current = Offline::Relation.new(Offline.world.results.select { |result| result.superseded_by_id.nil? })
  def round = world.round(round_id)
  def event_participant = world.participant(event_participant_id)
  def type = self.class.name

  def round=(round)
    self.round_id = round.id
  end

  def event_participant=(participant)
    self.event_participant_id = participant.id
  end

  # Another kind of result: the row keeps its place, in its new class.
  def update!(attributes)
    klass = (attributes[:type] || type).constantize
    attributes = attributes.except(:type)
    return super(attributes) if instance_of?(klass)

    row = klass.new(@attributes)
    index = world.results.index { |result| result.equal?(self) }
    world.results[index] = row if index
    @became = row
    row.update!(attributes)
  end

  def becomes(_klass) = @became || self
  def after_saving(_created) = world.results.any? { |result| result.equal?(self) } || world.results.push(self)
end

class EventParticipant
  columns :id, :name, :dropped, :dropped_at, :drop_reason, :waitlisted, :waitlist_position, :left_waitlist,
          :fixed_table, :final_position
  attr_reader :attributes
  attr_writer :loaded_results

  # The label the site shows (PlayerNames), as the copy brings it.
  def name = @attributes[:name]
  def event_id = event.id
  def all_results = Offline::Relation.new(world.results_by(:event_participant_id).fetch(id, []))
  def results = @loaded_results || self.class.scored(all_results)

  # publishable.current: of closed rounds, not replaced by a correction.
  def self.scored(rows) = rows.select { |result| result.superseded_by_id.nil? && result.round.finished_at }

  # Fresh copies at every call, as the site loads them again: what a copy worked out is never stale.
  def self.standings_for(event, **)
    rows = scored(Offline.world.results).group_by(&:event_participant_id)
    participants =
      event.event_participants.map do |participant|
        stored(participant.attributes).tap { |copy| copy.loaded_results = rows.fetch(participant.id, []) }
      end
    standings = Standings.new(event, participants)
    participants.each { |participant| participant.standings = standings }
  end

  def self.seated(event) = event.rounds.flat_map { |r| r.pods.flat_map { |pod| pod.seatings.map { |s| [r, pod, s] } } }

  def self.seat_counts_for(event, participant_ids: nil)
    seated(event).each_with_object({}) do |(round, _, seating), all|
      id = seating.event_participant_id
      next unless round.is_a?(SwissRound) && (round.finished_at || round.published)
      next if participant_ids&.exclude?(id)

      (all[id] ||= empty_seat_counts)[seating.order] += 1
    end
  end

  def self.small_pod_counts_for(event, participant_ids: nil)
    seated(event).each_with_object(Hash.new(0)) do |(round, pod, seating), all|
      id = seating.event_participant_id
      all[id] += 1 if round.is_a?(SwissRound) && pod.size == 3 && !participant_ids&.exclude?(id)
    end
  end

  def self.cut_ids(_event_id)
    cut = Offline.world.rounds.grep(SingleEliminationRound)
    advanced = cut.flat_map(&:results).grep(Advance)
    (cut.flat_map(&:seatings) + advanced).to_set(&:event_participant_id)
  end

  class Standings
    private

    def swiss_seatings(event)
      EventParticipant.seated(event).filter_map do |round, pod, seating|
        [pod.id, round.id, seating.event_participant_id] if round.finished_at && !round.is_a?(SingleEliminationRound)
      end
    end
  end

  # Callbacks
  def before_saving(_created) = (stamp_drop if dropped_changed?)
  def after_saving(created) = (rebuild_round if !created && dropped_previously_changed?)
end

# ---- What may be done now --------------------------------------------------------------------------------------------
module Offline
  # The one place that says yes or no: an action asks it, and so does the page (View#can). As the buttons of the
  # organizer's round page; stricter than the site's addresses, never looser.
  class Rules
    def initialize(event)
      @event = event
    end

    def latest = @event.rounds.max_by(&:number)

    def publish(round = latest)
      open!(round)
      refuse("already_published") if round.published
    end

    def clock(round = latest)
      open!(round)
      refuse("not_published") unless round.published
      refuse("already_started") if round.started_at
    end

    # The round that ends the event is closed on the site, where points, rankings and the feed follow.
    def close(round = latest)
      open!(round)
      refuse("not_published") unless round.published
      tables = round.blocking_pods.map(&:number)
      refuse("tables_open", tables: tables) if tables.any?
      refuse("close_online") if last?(round)
    end

    def cut(round = latest)
      refuse("no_cut") unless @event.rounds_info[:top]
      refuse("cut_made") unless @event.swiss?
      refuse("rounds_to_play") unless round.past? && round.last_swiss_round?
    end

    # Round 1 cannot be undone, as on the site; a closed one only by undoing the round after it.
    def undo_round(round = latest)
      open!(round)
      refuse("first_round") if round.number == 1
    end

    # A closed round too: a correction.
    def result(round) = (refuse("not_published") unless round.published)
    def drop(player) = (refuse("already_dropped") if player.dropped)
    def undo_drop(player) = (refuse("not_dropped") unless player.dropped)

    def last?(round)
      return round.last_single_elimination_round? if round.is_a?(SingleEliminationRound)

      round.last_swiss_round? && @event.rounds_info[:top].nil?
    end

    private

    def open!(round)
      refuse("not_the_latest_round") unless round.equal?(latest)
      refuse("round_closed") if round.past?
    end

    def refuse(code, **details) = raise(Refused.new(code, **details))
  end
end

# ---- The organizer's actions -----------------------------------------------------------------------------------------
module Offline
  class Engine
    # What an action may say: the same file the site reads the list with, so nothing accepted here is refused there.
    include NoInternet::Actions

    ACTIONS = %w[publish clock result drop undo_drop close undo_round cut].freeze
    # Not offered on the laptop yet: only the comparison with the site plays them (everything: true).
    LATER = %w[swap fix_table time_called].freeze
    # The page's words for an action that is not written as it should; "bad_action" for any other field.
    WORDS = { "do" => "unknown_action", "at" => "bad_time", "type" => "unknown_result" }.freeze
    TYPES = { "SwissRound" => %w[Win Draw], "SingleEliminationRound" => %w[Win Advance] }.freeze

    attr_reader :rules

    def initialize(copy, everything: false)
      check(copy)
      @actions = everything ? ACTIONS + LATER : ACTIONS
      @everything = everything
      @world = Offline.world = World.new(nil, Relation.new, Relation.new, Relation.new, 0)
      @world.event = Tournament.stored(copy["event"].transform_keys(&:to_sym))
      copy["participants"].each { |row| load_player(row) }
      copy["rounds"].sort_by { |row| row["number"] }.each { |row| load_round(row) }
      @rules = Rules.new(event)
    end

    def event = @world.event

    def run(action)
      name = action["do"]
      raise Refused, "unknown_action" unless @actions.include?(name)

      well_written!(action) unless @everything
      Offline.now = hour(action["at"])
      send(:"do_#{name}", action)
    ensure
      Offline.now = nil
    end

    # What NoInternet::Fingerprint.data reads from the database, read from memory.
    def data
      NoInternet::Fingerprint.compose(
        settings: NoInternet::Fingerprint::EVENT.map { |name| event.public_send(name) },
        players: @world.participants.map { |player| [player.id, player.dropped, player.fixed_table] },
        rounds: event.rounds.map { |round| round_data(round) }
      )
    end

    def fingerprint = NoInternet::Fingerprint.digest(data)

    private

    # seed: drawn when an event starts; without it the site and the laptop would each draw another.
    def check(copy)
      raise Refused, "other_version" unless copy.is_a?(Hash) && copy["version"] == VERSION

      event = copy["event"]
      raise Refused, "not_multiplayer" unless event.values_at("type", "format") == %w[Tournament multiplayer]
      raise Refused, "not_running" unless %w[swiss single_elimination].include?(event["state"]) && copy["rounds"].any?
      # 1, 2, 3…: the next one takes the number after them. An event from before the site saw to it may have two alike.
      raise Refused, "round_numbers" unless copy["rounds"].map { |row| row["number"] }.sort == [*1..copy["rounds"].size]
      raise Refused, "no_seed" if event.values_at("seed", "swiss_rounds_count", "top_cut_size").any?(&:nil?)
    end

    def well_written!(action)
      action!(action)
    rescue NoInternet::Shape::Invalid => e
      field = e.message
      raise Refused, "no_winner" if field == "winner" && action["winner"].nil?
      raise Refused, WORDS[field] if WORDS.key?(field)

      raise Refused.new("bad_action", field: field)
    end

    def hour(text)
      Time.iso8601(text) if text
    rescue ArgumentError, TypeError
      raise Refused, "bad_time"
    end

    # The copy holds nobody of the waiting list.
    def load_player(row)
      columns = row.transform_keys(&:to_sym)
      @world.participants << EventParticipant.stored(columns.merge(waitlisted: false, left_waitlist: false))
    end

    def load_round(row)
      columns = row.slice("number", "published", "started_at", "finished_at").transform_keys(&:to_sym)
      round = round_class(row["type"]).stored(columns.merge(id: @world.next_id("round")))
      @world.rounds << round
      row["pods"].sort_by { |pod| pod["number"] }.each { |pod| load_pod(round, pod) }
      row["results"].each { |result| load_result(round, result) }
    end

    def round_class(type) = [SwissRound, SingleEliminationRound].find { |kind| kind.name == type }

    def load_pod(round, row)
      pod = round.pods.build(id: @world.next_id("pod"), **row.except("seats").transform_keys(&:to_sym))
      row["seats"].each do |order, player|
        pod.seatings.build(id: @world.next_id("seating"), order: order, event_participant_id: player).changes_applied
      end
      pod.changes_applied
    end

    def load_result(round, row)
      raise Refused, "unknown_result" unless %w[Win Draw Loss Penalty Advance Eliminated].include?(row["type"])

      @world.results << row["type"].constantize.stored(id: @world.next_id("result"), round_id: round.id,
                                                       event_participant_id: row["player"])
    end

    def round_data(round)
      tables =
        round.pods.map do |pod|
          [pod.number, pod.size, pod.seatings.map { |seat| [seat.order, seat.event_participant_id] }]
        end
      { number: round.number, type: round.class.name, published: round.published, started_at: round.started_at,
        finished_at: round.finished_at, tables: tables,
        results: round.results.map { |result| [result.event_participant_id, result.type] } }
    end

    def round(action) = event.rounds.find { |round| round.number == action["round"] } || raise(Refused, "no_round")
    def pod(action, key = "table") = pod_numbered(round(action), action[key]) || raise(Refused, "no_table")
    def pod_numbered(round, number) = round.pods.find { |pod| pod.number == number }
    def player(action) = @world.participants.find { |p| p.id == action["player"] } || raise(Refused, "no_player")

    # Each action: the rules, then what the site's controller does.
    def do_publish(action)
      rules.publish(round = round(action))
      round.update!(published: true)
    end

    def do_clock(action)
      rules.clock(round = round(action))
      round.update!(started_at: Time.current)
    end

    def do_close(action)
      rules.close(round = round(action))
      round.close! || raise(Refused, "round_closed")
    end

    def do_cut(_action)
      rules.cut
      event.update!(state: "single_elimination")
    end

    # ResultsController#submit
    def do_result(action)
      pod = pod(action)
      rules.result(pod.round)
      Events::SubmitResultJob.perform_now(type: type(action, pod), event_participant: winner(action, pod),
                                          round: pod.round, pod: pod)
      pod.clear_report_state!
    end

    def type(action, pod)
      type = action["type"]
      return type if TYPES.fetch(pod.round.class.name).include?(type) || (@everything && type == "Penalty")

      raise Refused, type == "Draw" ? "draw_in_top_cut" : "unknown_result"
    end

    def winner(action, pod)
      return if action["type"] == "Draw"
      raise Refused, "no_winner" unless action["winner"]

      pod.event_participants.find { |player| player.id == action["winner"] } || raise(Refused, "not_seated")
    end

    # EventParticipantsController#drop
    def do_drop(action)
      rules.drop(player = player(action))
      reason = action["reason"] == "no_show" ? "no_show" : "drop"
      Registrations::Drop.call(participant: player, by: nil, reason: reason)
    end

    def do_undo_drop(action)
      rules.undo_drop(player = player(action))
      Registrations::UndoDrop.call(participant: player)
    end

    def do_undo_round(action)
      rules.undo_round(round = round(action))
      round.undo! || raise(Refused, "not_the_latest_round")
    end

    # ---- LATER
    # SeatingsController#swap
    def do_swap(action)
      from = seating(pod(action), action["player"])
      to = seating(pod(action, "with_table"), action["with_player"])
      to.event_participant_id, from.event_participant_id = from.event_participant_id, to.event_participant_id
      [to, from].each { |seat| seat.update!(assigned_by: "manual", cost: nil) }
    end

    def seating(pod, player)
      pod.seatings.find { |seat| seat.event_participant_id == player } || raise(Refused, "not_seated")
    end

    # The validations of event_participants.fixed_table: a table from 1 up, one player each; nil lets them move again.
    def do_fix_table(action)
      table = action["table"]
      raise Refused, "bad_table" unless table.nil? || (table.is_a?(Integer) && table.positive?)

      holder = table && @world.participants.find { |player| player.fixed_table == table }
      raise Refused, "table_taken" if holder && holder.id != action["player"]

      player(action).update!(fixed_table: table)
    end

    # ResultsController#timeout
    def do_time_called(action)
      pod = pod(action)
      raise Refused, "not_in_the_cut" unless pod.round.is_a?(SingleEliminationRound)

      Results::Timeout.call(pod: pod)
      pod.clear_report_state! if event.top_cut_timeout_rule == "highest_seed_advances"
    end
  end
end

# ---- What the page shows ---------------------------------------------------------------------------------------------
module Offline
  class View
    STEPS = %i[publish clock close cut undo_round].freeze
    WON = %w[Win Advance].freeze

    def initialize(engine)
      @event = engine.event
      @rules = engine.rules
      @field = EventParticipant.standings_for(@event)
      @ranked = Feeds::Standings.ranked(@event, @field)
      @place = @ranked.each.with_index(1).to_h { |player, place| [player.id, place] }
    end

    def to_h
      { event: event, rounds: rounds.map { |round| round_row(round) }, players: players, standings: standings,
        can: can, step: step, print: print }
    end

    private

    def rounds = @rounds ||= @event.rounds.sort_by(&:number)

    def event
      { id: @event.id, name: @event.name, state: @event.state, round: rounds.last.number,
        swiss_rounds: @event.number_of_swiss_rounds, cut: @event.top_cut_size,
        cut_rounds: @event.number_of_single_elimination_rounds }
    end

    # top: the players still in at a cut round ("Top 16"); final: the one named Finals.
    def round_row(round)
      { number: round.number, **(round.is_a?(SwissRound) ? swiss(round) : cut(round)), last: @rules.last?(round),
        published: round.published == true, started_at: hour(round.started_at), closed_at: hour(round.finished_at),
        later_published: rounds.any? { |other| other.number > round.number && other.published },
        tables: tables(round), byes: byes(round) }
    end

    # minutes: of the clock (SwissRound#duration, SingleEliminationRound#duration); the final has none.
    def swiss(_round) = { kind: "swiss", top: nil, final: false, minutes: @event.round_minutes }

    def cut(round)
      final = round.last_single_elimination_round?
      stage = Tournaments::TopCut.for(@event.top_cut_size).stages[round.number - @event.number_of_swiss_rounds - 1]
      { kind: "cut", top: stage && (stage[:byes] + (stage[:pods] * 4)), final: final,
        minutes: (@event.top_cut_round_minutes unless final) }
    end

    # The copy brings hours as text.
    def hour(time) = time.respond_to?(:iso8601) ? time.getutc.iso8601(3) : time

    # open: why the table still holds the round (no_result, disputed), or nil.
    def tables(round)
      results = round.results.to_h { |result| [result.event_participant_id, result.type] }
      round.pods.sort_by(&:number).map do |pod|
        seats =
          pod.seatings.sort_by(&:order).map do |seat|
            { seat: seat.order, player: seat.event_participant_id, name: seat.event_participant.name,
              result: results[seat.event_participant_id] }
          end
        { number: pod.number, size: pod.size, extra_time: pod.extra_time, seats: seats, result: table_result(seats),
          open: why_open(pod.report_status) }
      end
    end

    def why_open(status)
      return if status == :completed

      status == :disputed ? "disputed" : "no_result"
    end

    # { type: "Win" | "Draw" | "Advance", winner: id }, or nil while a seat has none. A table with only penalties and
    # losses, which the site can hold, has no winner to name.
    def table_result(seats)
      return if seats.any? { |seat| seat[:result].nil? }
      return { type: "Draw", winner: nil } if seats.any? { |seat| seat[:result] == "Draw" }

      won = seats.find { |seat| WON.include?(seat[:result]) }
      { type: won&.fetch(:result), winner: won&.fetch(:player) }
    end

    # Best ranked first, as the round page (Round#ranked_byes).
    def byes(round)
      free = round.results.grep(Advance).map(&:event_participant_id) - round.seatings.map(&:event_participant_id)
      @field.select { |player| free.include?(player.id) }.sort_by { |player| [-player.rank_score, player.id] }.map(&:id)
    end

    # out: knocked out of the cut or left behind by it.
    def players
      @field.to_h do |player|
        [player.id, { name: player.name, status: status(player), points: player.match_points,
                      fixed_table: player.fixed_table }]
      end
    end

    def status(player)
      return "dropped" if player.dropped

      player.eliminated? ? "out" : "playing"
    end

    def standings
      @ranked.map do |player|
        { place: @place[player.id], player: player.id, name: player.name, dropped: player.dropped == true,
          points: player.match_points, wins: player.number_of_wins, losses: player.number_of_losses,
          draws: player.number_of_draws, byes: player.number_of_byes, owr: player.opponents_win_rate,
          beaten: player.opponents_beaten, unique: player.unique_opponents, seats: player.seat_counts.values }
      end
    end

    # { publish: { ok: true }, close: { ok: false, why: "tables_open", tables: [3, 7] }, ... } for the latest round.
    def can
      @can ||=
        STEPS.to_h do |step|
          @rules.public_send(step)
          [step, { ok: true }]
        rescue Refused => e
          [step, { ok: false, why: e.message, **e.details }]
        end
    end

    # The one next thing: publish, clock, results (tables still open), close, cut or close_online.
    def step
      ready = %i[publish clock close cut].find { |step| can[step][:ok] }
      return ready if ready

      { "tables_open" => :results, "close_online" => :close_online }[can[:close][:why]]
    end

    # The latest round on paper: the tables come from rounds; names is the list for the wall, A to Z.
    def print
      names =
        tables(rounds.last).flat_map do |table|
          table[:seats].map { |seat| { name: seat[:name], table: table[:number], seat: seat[:seat] } }
        end
      names += byes(rounds.last).map { |id| { name: Offline.world.participant(id).name, table: nil, seat: nil } }
      { round: rounds.last.number, names: names.sort_by { |row| [letters(row[:name]), row[:name], row[:table].to_i] } }
    end

    # Accents and capitals do not move a name.
    def letters(name) = name.unicode_normalize(:nfkd).gsub(/\p{Mn}/, "").downcase.strip
  end

  # One event on one laptop: the copy, the actions accepted since, and the event as it stands after them. An action
  # that is refused or fails leaves no trace: the event is made again from the copy and the accepted actions.
  class Desk
    FAULTS = [StandardError, ScriptError, SystemStackError, NoMemoryError].freeze

    # Why not: a word the page has a sentence for, with what the sentence needs; "fault" is a mistake of the program.
    def self.refusal(error)
      case error
      when Refused then { ok: false, error: error.message, **error.details }
      when Results::NotAllowed then { ok: false, error: error.message }
      else { ok: false, error: "fault", detail: "#{error.class}: #{error.message[0, 200]}" }
      end
    end

    def initialize(copy, log = [], everything: false)
      @copy = copy
      @log = log.dup
      @everything = everything
      rebuild
    end

    # Its hour is kept with it, so making the event again gives the same hours.
    def act(action)
      return answer.merge(self.class.refusal(Refused.new("too_many_actions"))) if full?

      action = { "at" => Time.now.utc.iso8601(3), **action }
      @engine.run(action)
      answer.tap { @log << action }
    rescue *FAULTS => e
      rebuild
      answer.merge(self.class.refusal(e))
    end

    # The site reads no longer list.
    def full? = @log.size >= NoInternet::Actions::MAX_ACTIONS

    def answer = looking { { state: View.new(@engine).to_h } }
    def data = looking { { data: @engine.data } }

    private

    def looking = Offline.world.looking { { ok: true, error: nil, fingerprint: @engine.fingerprint, **yield } }

    # A copy or a log that carries fingerprints must give the same ones here.
    def rebuild
      @engine = Engine.new(@copy, everything: @everything)
      raise Refused, "copy_differs" unless same?(@copy)

      @log.each { |action| replay(action) }
    end

    def replay(action)
      @engine.run(action)
      raise Refused, "other_tables" unless same?(action)
    rescue *FAULTS => e
      raise Refused.new("log_differs", n: action["n"], because: e.message[0, 200])
    end

    def same?(row) = row["fingerprint"].nil? || row["fingerprint"] == @engine.fingerprint
  end

  # The page's only door: one JSON text in, one out; it never raises.
  #   { "open": { "copy":, "log": [] } }   { "act": { "do": "publish", "round": 2, "at": "2026-12-24T15:42:00Z" } }
  #   { "state": true }                    { "data": true }  what the fingerprint is made of
  def self.call(text)
    JSON.generate(answer(JSON.parse(text)))
  rescue *Desk::FAULTS => e
    JSON.generate(Desk.refusal(e))
  end

  def self.answer(call)
    if (opened = call["open"])
      @desk = nil
      @desk = Desk.new(opened["copy"], opened["log"] || [], everything: opened["everything"] == true)
      return @desk.answer
    end
    raise Refused, "nothing_open" unless @desk
    return @desk.act(call["act"]) if call["act"]

    call["data"] ? @desk.data : @desk.answer
  end
end

if $PROGRAM_NAME == __FILE__
  $stdin.set_encoding(Encoding::UTF_8)
  $stdin.each_line { |line| $stdout.puts(Offline.call(line)) }
end
# rubocop:enable Rails, Metrics, Style/OneClassPerFile, Style/SuperArguments, Naming/PredicateMethod
