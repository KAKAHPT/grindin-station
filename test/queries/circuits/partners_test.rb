# frozen_string_literal: true

require "test_helper"

# Who organizes a circuit (owner, 2026-12-20): its host, then every approved organizer account that owns one of its
# listed events or is on one's Staff as an organizer. Plain staff users, judges, scorekeepers and casters never count.
module Circuits
  class PartnersTest < ActiveSupport::TestCase # rubocop:disable Metrics/ClassLength
    setup do
      @host = event_organizers(:standard_organizer)
      @circuit = circuits(:standard_circuit)
      @circuit.update!(event_organizer: @host)
      @stage = stage("Stage 1", @host, 10.days.from_now)
    end

    test "the host comes first, even without events, and alone there is no partner" do
      partners = Partners.new(@circuit, [])

      assert_equal [@host], partners.entries.map(&:organizer)
      assert partners.entries.first.host
      assert_empty partners.partners
      assert_not partners.any_partner?
    end

    test "the owner of a circuit event is a partner" do
      braga = organizer("Braga Grinders")
      event = stage("Minho Cup", braga, 20.days.from_now)

      assert_equal [braga], partners([@stage, event]).partners.map(&:organizer)
    end

    test "an organizer account on the Staff as organizer is a partner" do
      lisboa = organizer("Lisboa cEDH")
      EventStaff.create!(event: @stage, user: lisboa.user, role: "organizer")

      partners = partners([@stage])
      assert_equal [lisboa], partners.partners.map(&:organizer)
      assert partners.any_partner?
    end

    test "a staff member without an organizer account is not a partner" do
      EventStaff.create!(event: @stage, user: user("Rui Fernandes"), role: "organizer")

      assert_empty partners([@stage]).partners
    end

    test "judges, scorekeepers and casters are not partners" do
      %w[judge scorekeeper caster].each do |role|
        EventStaff.create!(event: @stage, user: organizer("Staff #{role}").user, role: role)
      end

      assert_empty partners([@stage]).partners
    end

    test "a suspended organizer and a removed account are not partners" do
      suspended = organizer("Gone Store")
      suspended.update!(suspended_at: Time.current)
      removed = organizer("Removed Store")
      removed.user.update_columns(anonymized_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      [suspended, removed].each { |org| EventStaff.create!(event: @stage, user: org.user, role: "organizer") }

      assert_empty partners([@stage]).partners
    end

    test "one entry per partner across events" do
      braga = organizer("Braga Grinders")
      owned = stage("Minho Cup", braga, 20.days.from_now)
      EventStaff.create!(event: @stage, user: braga.user, role: "organizer")

      entries = partners([@stage, owned]).partners
      assert_equal [braga], entries.map(&:organizer)
      assert_equal 2, entries.first.events.size
    end

    test "the host on its own Staff stays one host entry" do
      other = stage("Stage 2", @host, 30.days.from_now)
      EventStaff.create!(event: other, user: @host.user, role: "organizer")

      entries = partners([@stage, other]).entries
      assert_equal [@host], entries.map(&:organizer)
      assert_equal 2, entries.first.events.size
    end

    test "an event being played counts as the partner's next event" do
      playing = organizer("Zeta Club")
      waiting = organizer("Alpha Club")
      league = stage("Running", playing, 2.hours.ago)
      league.update!(end_time: 3.days.from_now)
      events = [@stage, league, stage("Over", waiting, 9.days.ago)]

      entries = partners(events).partners
      assert_equal [playing, waiting], entries.map(&:organizer)
      assert_equal league, entries.first.next_event
    end

    test "a suspended host still heads the list" do
      @host.update!(suspended_at: Time.current)

      assert_equal @host, partners([@stage]).entries.first.organizer
    end

    test "partners by their next event, soonest first, then those with none by name" do
      late = organizer("Zeta Club")
      soon = organizer("Omega Club")
      past_b = organizer("Beta Club")
      past_a = organizer("Alpha Club")
      events = [@stage, stage("Late", late, 40.days.from_now), stage("Soon", soon, 5.days.from_now),
                stage("Past B", past_b, 5.days.ago), stage("Past A", past_a, 9.days.ago)]

      assert_equal [soon, late, past_a, past_b], partners(events).partners.map(&:organizer)
      assert_nil partners(events).partners.last.next_event
    end

    test "only the events given count" do
      canceled = stage("Canceled", @host, 15.days.from_now)
      EventStaff.create!(event: canceled, user: organizer("Lisboa cEDH").user, role: "organizer")

      assert_empty partners([@stage]).partners
    end

    test "the partners and their pictures take a fixed number of queries" do
      one = [@stage, stage("A", organizer("Club A"), 3.days.from_now)]
      queries_one = count_queries { partners(one).entries.each { |entry| entry.picture&.attached? } }
      many = one + %w[B C D].map { |name| stage(name, organizer("Club #{name}"), 4.days.from_now) }
      queries_many = count_queries { partners(many).entries.each { |entry| entry.picture&.attached? } }

      assert_operator queries_many, :<=, queries_one
    end

    private

    def partners(events) = Partners.new(@circuit, events)

    def user(name)
      handle = name.parameterize
      User.create!(name: name, handle: handle, email_address: "#{handle}@example.com", password: "password123")
    end

    def organizer(name) = EventOrganizer.create!(user: user(name), name: name)

    # Another organizer's event joins only through an approved request (Event#circuit_of_the_same_organizer); the
    # query reads the events it is given, so theirs are simply left outside the circuit here.
    def stage(name, owner, start)
      circuit = @circuit if owner == @host
      Tournament.create!(name: name, event_organizer: owner, circuit: circuit, state: :registration_open,
                         start_time: start, end_time: start + 8.hours)
    end

    def count_queries(&block)
      count = 0
      counter = ->(*, payload) { count += 1 unless payload[:name] == "SCHEMA" || payload[:cached] }
      ActiveSupport::Notifications.subscribed(counter, "sql.active_record", &block)
      count
    end
  end
end
