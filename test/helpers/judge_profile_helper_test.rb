# frozen_string_literal: true

require "test_helper"

# The judge's page in words (2026-12-27): the line under the name, the marks and the record's sentences.
class JudgeProfileHelperTest < ActionView::TestCase
  include ProfilesHelper
  include EventsHelper

  Record = Struct.new(:since, :tournaments_count, :leagues_count, :organizers_count, :largest_event,
                      :results_corrected, :rounds_closed, :plays, :countries)

  test "the line under the name: the country only when it is another one than the player's" do
    user = User.new(judge_kind: "community", judge_country: "PT", country: "PT", judge_languages: "Português, English",
                    judge_available: true)
    assert_equal "Community judge · Português, English · Available for events", judge_profile_line(user)

    user.country = "ES"
    assert_equal "Community judge · Portugal · Português, English · Available for events", judge_profile_line(user)
    assert_equal "Community judge", judge_profile_line(User.new(judge_kind: "community", judge_available: false))
  end

  test "the record as sentences, without what is zero" do
    record = Record.new(Date.new(2026, 4, 3), 8, 0, 2, 64, 0, 1, { "multiplayer" => 5, "modern" => 3 },
                        { "PT" => 6, "ES" => 2 })

    facts = judge_facts(User.new(judge_verified_at: Time.zone.local(2026, 11, 2)), record).map(&:last)
    assert_equal ["Verified 2 Nov 2026", "Judge since April 2026", "8 tournaments (Commander / cEDH 5, Modern 3)",
                  "2 organizers (Portugal, Spain)", "Largest event with 64 players",
                  "1 round closed in the last 12 months"],
                 facts
  end

  test "the largest event is said in the singular too" do
    %i[en pt es].each do |locale|
      assert_match(/(player|jogador|jugador)\z/, I18n.t("profiles.judge.facts.largest", count: 1, locale: locale))
    end
  end

  test "each figure has its own hidden mark" do
    marks = %i[events head_judge calls].map { |key| judge_figure_icon(key, "pp-mark") }
    assert_equal 3, marks.uniq.size
    marks.each { |mark| assert_includes mark, 'aria-hidden="true"' }
    assert_raises(KeyError) { judge_figure_icon(:other, "x") }
  end
end
