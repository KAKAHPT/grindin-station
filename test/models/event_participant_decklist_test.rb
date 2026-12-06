# frozen_string_literal: true

require "test_helper"

# Owner, 2026-12-06: a decklist is always a Moxfield link; the commander is picked from the official list.
class EventParticipantDecklistTest < ActiveSupport::TestCase
  setup do
    @participant = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                           state: :registration_open).event_participants.first
    ["Tymna the Weaver", "Kraum, Ludevic's Opus", "Séance Board"].each { |name| CommanderCard.create!(name: name) }
  end

  test "only a Moxfield deck link is accepted, and it is stored as an https address" do
    ["https://moxfield.com/decks/aBc-123_x", "moxfield.com/decks/abc123", " www.moxfield.com/decks/abc123/ ",
     "http://www.moxfield.com/decks/abc123?foo=1"].each do |link|
      assert @participant.update(decklist: link), link
      assert_match %r{\Ahttps://(www\.)?moxfield\.com/decks/abc}i, @participant.decklist
    end

    ["Kinnan, Bonder Prodigy", "https://archidekt.com/decks/1", "https://moxfield.com/users/me",
     "https://evil.com/moxfield.com/decks/abc", "https://moxfield.com.evil.com/decks/abc",
     "javascript:alert(1)//moxfield.com/decks/abc"].each do |text|
      assert_not @participant.update(decklist: text), text
      assert_includes @participant.errors[:decklist],
                      I18n.t("activerecord.errors.models.event_participant.attributes.decklist.moxfield")
    end
    assert @participant.update(decklist: "")
  end

  test "an older decklist that is not a Moxfield link does not stop other changes" do
    @participant.update_columns(decklist: "Kinnan, Bonder Prodigy") # rubocop:disable Rails/SkipsModelValidations
    assert @participant.update(checked_in: true)
    assert_equal "Kinnan, Bonder Prodigy", @participant.commander_text
  end

  test "commanders are saved by their real names, however they were typed" do
    @participant.update!(decklist: "https://moxfield.com/decks/abc123",
                         commanders: ["  tymna THE weaver ", "kraum, ludevic's opus"])
    assert_equal "Tymna the Weaver / Kraum, Ludevic's Opus", @participant.commander
    assert_equal ["Tymna the Weaver", "Kraum, Ludevic's Opus"], @participant.commanders
    assert_equal "Tymna the Weaver / Kraum, Ludevic's Opus", @participant.commander_text

    @participant.update!(commanders: ["seance board", ""])
    assert_equal "Séance Board", @participant.commander
    @participant.update!(commanders: ["Tymna the Weaver", "Tymna the Weaver"])
    assert_equal "Tymna the Weaver", @participant.commander
    @participant.update!(commanders: ["", ""])
    assert_nil @participant.commander
    assert_nil @participant.commander_text
  end

  test "a name that is not in the list is refused and the saved commander stays" do
    @participant.update!(commanders: ["Tymna the Weaver"])

    assert_not @participant.update(commanders: ["Tymna the Weaver", "Blue Farm"])
    assert_includes @participant.errors[:commander],
                    I18n.t("activerecord.errors.models.event_participant.attributes.commander.not_in_list",
                           name: "Blue Farm")
    assert_equal "Tymna the Weaver", @participant.reload.commander
  end
end
