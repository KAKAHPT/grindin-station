# frozen_string_literal: true

require "application_system_test_case"

# Phones only (owner on staging, 2026-12-12): the player's picture rises out of the top of the Menu bar with their
# place beside it, and under them, centred, their wins-losses-draws as bare numbers (no W, L, D, no win rate). On a
# league page and on a tournament's pages once it has started.
class ViewerChipPhoneTest < ApplicationSystemTestCase
  test "on a league page the picture rises out of the Menu bar, the place beside it, the record centred under" do
    league = LeagueBuilder.build(players: 5, organizer: users(:organizer_user).event_organizer)
    user = league.event_participants.first.player.user
    user.update!(password: "password123")
    use_phone_viewport(width: 390, height: 844)
    sign_in_as(user)
    visit league_path(league, tab: "about")

    within("[data-tabs-drawer]") do
      assert_selector "[data-viewer-chip] [data-viewer-rank]", text: /\A#\d+\z/
      assert_selector "[data-viewer-chip] [data-viewer-record]", exact_text: "0-0-0"
      assert_no_selector "[data-league-win-label]"
    end
    assert_chip_shape
  end

  test "on a running tournament the chip shows the place after the last closed round and sits beside My table" do
    tournament, participant = tournament_after_round_one
    use_phone_viewport(width: 390, height: 844)
    sign_in_as(participant.player.user)
    visit play_standings_path(tournament.slug)

    within("[data-tabs-drawer]") do
      assert_selector "[data-viewer-rank]", exact_text: "#3"
      assert_selector "[data-viewer-record]", exact_text: "1-0-0"
      # Beside the chip, My table is a round button with the table's pin, so the page's name keeps its room.
      assert_selector "a[data-viewer-table][aria-label='#{I18n.t('play.nav.my_table')}']"
    end
    assert_chip_shape
    cut = page.evaluate_script("(() => { const h = document.querySelector('[data-tabs-drawer-here]'); " \
                               "return h.scrollWidth > h.clientWidth })()")
    assert_not cut, "the page's name is cut short"
  end

  test "a tournament that has not started shows no chip" do
    tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer),
                                         state: :registration_open)
    user = tournament.event_participants.first.player.user
    user.update!(password: "password123")
    use_phone_viewport(width: 390, height: 844)
    sign_in_as(user)
    visit play_event_path(tournament.slug)
    assert_selector "[data-tabs-drawer]"
    assert_no_selector "[data-viewer-chip]"
  end

  private

  def tournament_after_round_one # rubocop:disable Metrics/AbcSize
    tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    round = tournament.rounds.create!(type: SwissRound, number: 1)
    round.update!(published: true, started_at: 1.hour.ago)
    TournamentBuilder.play_round!(tournament, winners: { 1 => 0, 2 => 0 })
    tournament.rounds.create!(type: SwissRound, number: 2).update!(published: true, started_at: 1.minute.ago)
    winner = round.pods.find_by!(number: 1).seatings.order(:order).first.event_participant
    StandingsSnapshot.create!(event: tournament, event_participant: winner, round_number: 1, rank: 3)
    winner.player.user.update!(password: "password123")
    [tournament, winner]
  end

  # The picture's top is above the bar's top edge, the record is centred under the picture's row, and nothing on
  # the page scrolls sideways.
  def assert_chip_shape # rubocop:disable Metrics/MethodLength
    shape = page.evaluate_script(<<~JS)
      (() => {
        const bar = document.querySelector("[data-tabs-drawer]").getBoundingClientRect();
        const pic = document.querySelector("[data-viewer-pic]").getBoundingClientRect();
        const top = document.querySelector("[data-viewer-chip] .viewer-chip-top").getBoundingClientRect();
        const rec = document.querySelector("[data-viewer-record]").getBoundingClientRect();
        return { rises: pic.top < bar.top - 4, inside: pic.bottom > bar.top,
                 centred: Math.abs((rec.left + rec.right) / 2 - (top.left + top.right) / 2) <= 2,
                 under: rec.top >= pic.bottom - 2, wide: document.documentElement.scrollWidth };
      })()
    JS
    assert shape["rises"], "the picture does not rise out of the bar"
    assert shape["inside"], "the picture has left the bar altogether"
    assert shape["centred"], "the record is not centred under the picture and place"
    assert shape["under"], "the record is not under the picture"
    assert_equal 390, shape["wide"], "the page scrolls sideways"
  end
end
