# frozen_string_literal: true

require "test_helper"

class AnnouncementTest < ActiveSupport::TestCase
  test "a strip needs its kind, its text in English and its hours; a bell notice only the text" do
    strip = Announcement.new(place: "top", audience: "everyone")

    assert_not strip.valid?
    assert_equal %i[body_en ends_at kind starts_at], strip.errors.attribute_names.sort
    assert_predicate Announcement.new(place: "bell", audience: "players", body_en: "Hello"), :valid?
  end

  test "it ends after it starts, and not in the past" do
    assert_includes build(ends_at: 3.hours.ago, starts_at: 2.hours.ago).tap(&:valid?).errors, :ends_at
    assert_includes build(ends_at: 1.hour.ago, starts_at: 2.hours.ago).tap(&:valid?).errors, :ends_at
  end

  test "the link is a full web address" do
    assert_not_predicate build(link: "javascript:alert(1)"), :valid?
    assert_not_predicate build(link: "grindinstation"), :valid?
    assert_equal "https://grindinstation.gg", build(link: "grindinstation.gg").tap(&:valid?).link
    assert_predicate build(link: "https://grindinstation.gg/leagues"), :valid?
  end

  test "each language reads its own text, and English without one" do
    strip = build(body_en: "Down at 23:00", body_pt: "Parado às 23:00", body_es: " ")

    assert_equal "Parado às 23:00", I18n.with_locale(:pt) { strip.body }
    assert_equal("Down at 23:00", I18n.with_locale(:es) { strip.body })
  end

  test "a strip shows from its start to its end, unless taken down" do
    strip = create
    assert_equal strip, shown_to(nil)

    travel_to(3.hours.from_now) { assert_nil shown_to(nil) }
    strip.update_columns(starts_at: 1.hour.from_now) # rubocop:disable Rails/SkipsModelValidations
    assert_nil shown_to(nil)

    strip.update_columns(starts_at: 1.hour.ago, taken_down_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    assert_nil shown_to(nil)
  end

  test "organizers and players see theirs, a visitor neither" do
    organizer = users(:organizer_user)
    player = event_participants(:small_event_participant_one).player.user
    create(audience: "organizers")
    assert shown_to(organizer)
    assert_nil shown_to(nil)
    organizer.event_organizer.update!(suspended_at: Time.current)
    assert_nil shown_to(organizer.reload)

    Announcement.delete_all
    create(audience: "players")
    assert shown_to(player)
    assert_nil shown_to(nil)
    assert_nil shown_to(User.create!(name: "New", email_address: "new@example.com", password: "password123"))
  end

  test "a notice for one organizer is theirs alone" do
    chosen = users(:organizer_user)
    other = users(:player_two).tap { |user| EventOrganizer.create!(user: user) }
    strip = create(audience: "organizers", recipient: chosen)

    assert_equal strip, shown_to(chosen)
    [other, users(:player_one), nil].each { |reader| assert_nil shown_to(reader) }
    assert_equal [chosen.id], strip.recipients.ids
  end

  test "the one organizer has to be one with access, and only counts among organizers" do
    assert_includes build(audience: "organizers", recipient: users(:player_one)).tap(&:valid?).errors, :recipient_id
    assert_includes build(audience: "organizers", recipient_id: SecureRandom.uuid).tap(&:valid?).errors, :recipient_id
    everyone = build(audience: "everyone", recipient: users(:organizer_user))
    assert_predicate everyone, :valid?
    assert_nil everyone.recipient_id
  end

  test "one at a time: urgent first, then the notice, then the good news, without those closed" do
    good, warn, urgent = %w[good warn urgent].map { |kind| create(kind: kind) }

    assert_equal urgent, shown_to(nil)
    assert_equal warn, shown_to(nil, closed: [urgent.id])
    assert_equal good, shown_to(nil, closed: [urgent.id, warn.id])
  end

  test "who gets a bell notice: usable accounts only, organizers with access, players with an event" do
    everyone = Announcement.recipients("everyone")
    gone = users(:player_one)
    assert_includes everyone, gone
    gone.update_columns(blocked_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    assert_not_includes Announcement.recipients("everyone"), gone

    organizer = users(:organizer_user)
    assert_includes Announcement.recipients("organizers"), organizer
    organizer.event_organizer.update!(suspended_at: Time.current)
    assert_not_includes Announcement.recipients("organizers"), organizer

    fresh = User.create!(name: "New", email_address: "new@example.com", password: "password123")
    assert_includes Announcement.recipients("everyone"), fresh
    assert_not_includes Announcement.recipients("players"), fresh
    assert_not_empty Announcement.recipients("players")
  end

  private

  def build(**attributes)
    Announcement.new({ place: "top", audience: "everyone", kind: "warn", body_en: "Down at 23:00",
                       starts_at: 1.minute.ago, ends_at: 2.hours.from_now }.merge(attributes))
  end

  def create(**) = build(**).tap(&:save!)

  def shown_to(user, closed: []) = Announcement.shown_to(user, closed: closed)
end
