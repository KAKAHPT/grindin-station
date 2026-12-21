# frozen_string_literal: true

require "test_helper"

# An event's own address (owner, 2026-12-21): made from the name, or chosen by the organizer; every address it had
# keeps leading to it, so a link already shared never breaks.
class EventLinkTest < ActiveSupport::TestCase
  setup do
    @organizer = event_organizers(:standard_organizer)
  end

  def tournament(name, **attrs)
    Tournament.create!(name: name, event_organizer: @organizer, start_time: 1.week.from_now,
                       end_time: 1.week.from_now + 8.hours, **attrs)
  end

  test "a new event's address is made from its name, accents kept as letters" do
    assert_equal "liga-acores-1", tournament("Liga Açores #1").slug
    assert_equal "liga-acores-1-2", tournament("Liga Açores #1").slug
  end

  test "a name with no letters still gets an address" do
    assert_equal "event", tournament("★★★").slug
  end

  test "the organizer's own address is tidied into letters, digits and hyphens" do
    assert_equal "sal-league", tournament("Anything", slug: "  SAL League! ").slug
  end

  test "an address already used by another event, now or before, is refused" do
    other = tournament("Weekly")
    other.update!(slug: "weekly-new")
    event = tournament("Other")

    assert_not event.update(slug: "weekly-new")
    assert_predicate event.errors.where(:slug, :taken), :any?
    assert_not event.update(slug: "weekly")
    assert_predicate event.errors.where(:slug, :taken), :any?
  end

  test "an address that looks like an event's code is refused" do
    event = tournament("Other")

    assert_not event.update(slug: SecureRandom.uuid)
    assert_predicate event.errors.where(:slug, :invalid), :any?
  end

  test "a changed address keeps the old one leading to the event" do
    event = tournament("Weekly")
    event.update!(slug: "weekly-sal")
    event.update!(slug: "sal-weekly")

    assert_equal event, Tournament.at_link("weekly")
    assert_equal event, Tournament.at_link("weekly-sal")
    assert_equal event, Tournament.at_link("sal-weekly")
    assert_nil Tournament.at_link("nothing-here")
  end

  test "going back to an old address takes it out of the old ones" do
    event = tournament("Weekly")
    event.update!(slug: "weekly-sal")
    event.update!(slug: "weekly")

    assert_equal ["weekly-sal"], event.old_slugs.pluck(:slug)
  end

  test "a new event never takes another event's old address" do
    tournament("Weekly").update!(slug: "weekly-sal")

    assert_equal "weekly-2", tournament("Weekly").slug
  end

  test "an event with an older address saves untouched while its address does not change" do
    event = tournament("Old")
    event.update_columns(slug: "old--address") # rubocop:disable Rails/SkipsModelValidations
    event.reload

    assert event.update(name: "Old renamed")
    assert_equal "old--address", event.reload.slug
  end

  test "an emptied address is made again from the name" do
    event = tournament("Spring Open")
    event.update!(slug: "spring")
    event.update!(slug: "")

    assert_equal "spring-open", event.reload.slug
  end
end
