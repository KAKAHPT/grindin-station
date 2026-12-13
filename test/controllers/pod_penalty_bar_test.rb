# frozen_string_literal: true

require "test_helper"

# A game loss given to a player shows at once as a red bar on their row of the table (owner, 2026-12-13): on the public
# pairings, on My table, in the Judge Center and on the organizer's round page. A match loss and a disqualification
# show the same way; a warning shows nothing. Giving or removing one refreshes the open pages.
class PodPenaltyBarTest < ActionDispatch::IntegrationTest
  include ActionCable::TestHelper

  setup do
    @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    @round = @tournament.rounds.create!(type: SwissRound, number: 1)
    @round.update!(published: true, started_at: Time.current)
    @pod = @round.pods.order(:number).first
    @punished, @other = @pod.event_participants.to_a.first(2)
  end

  test "a game loss is a red bar with its name on the player's row of the public pairings" do
    give(:game_loss)
    get play_pairings_path(@tournament.slug)

    assert_select "[data-pairing-table] li[data-participant-id='#{@punished.id}'][data-penalty=game_loss]" do
      assert_select "[data-penalty-word]", text: I18n.t("pod_penalty.game_loss")
    end
    assert_select "li[data-participant-id='#{@other.id}'][data-penalty]", count: 0
  end

  test "a warning shows nothing on the table" do
    give(:warning)
    get play_pairings_path(@tournament.slug)

    assert_select "li[data-penalty]", count: 0
  end

  test "the worst penalty wins when a player has two" do
    give(:game_loss)
    give(:disqualification)
    get play_pairings_path(@tournament.slug)

    assert_select "li[data-participant-id='#{@punished.id}'][data-penalty=disqualification] [data-penalty-word]",
                  text: I18n.t("pod_penalty.disqualification")
  end

  test "a penalty given at another table of the round does not mark this one" do
    other_pod = @round.pods.where.not(id: @pod.id).first
    Infraction.create!(event: @tournament, pod: other_pod, player: @punished.player, kind: "game_play_errors",
                       category: "game_rule_violation", penalty: "game_loss", description: "Elsewhere")
    get play_pairings_path(@tournament.slug)

    assert_select "li[data-penalty]", count: 0
  end

  test "My table shows the bar too" do
    give(:game_loss)
    user = @other.player.user
    user.update!(password: "password123")
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    get play_me_path(@tournament.slug)

    assert_select "li[data-penalty=game_loss]", text: /#{Regexp.escape(@punished.name)}/
  end

  test "the Judge Center and the round page show the bar" do
    give(:match_loss)
    sign_in_organizer

    get organizer_tournament_judge_calls_path(@tournament)
    seat = "[data-judge-table='#{@pod.number}'] li[data-judge-seat][data-penalty=match_loss]"
    assert_select "#{seat} [data-penalty-word]",
                  text: I18n.t("pod_penalty.match_loss")

    get organizer_tournament_round_path(@tournament, @round)
    assert_select "#pod_#{@pod.id} li[data-penalty=match_loss] [data-penalty-word]",
                  text: I18n.t("pod_penalty.match_loss")
  end

  test "giving and removing a game loss refreshes the pairings, the round page and the Judge Center" do
    sign_in_organizer
    streams = [LiveBroadcasts.pairings_stream(@tournament.id), LiveBroadcasts.round_stream(@round.id),
               LiveBroadcasts.judge_center_stream(@tournament.id)]

    post organizer_tournament_infractions_path(@tournament), params: {
      back: "judge", infraction: { player_id: @punished.player_id, pod_id: @pod.id, kind: "game_play_errors",
                                   category: "game_rule_violation", penalty: "game_loss", description: "Drew extra" }
    }
    drain_jobs
    sent = streams.index_with { |stream| broadcasts(stream).size }
    sent.each { |stream, count| assert_operator count, :>=, 1, stream }

    infraction = Infraction.last
    delete organizer_tournament_event_participant_infraction_path(@tournament, @punished, infraction)
    drain_jobs
    streams.each { |stream| assert_operator broadcasts(stream).size, :>, sent[stream], stream }
  end

  private

  def give(penalty)
    Infraction.create!(event: @tournament, pod: @pod, player: @punished.player, kind: "game_play_errors",
                       category: "game_rule_violation", penalty: penalty.to_s, description: "Drew extra cards")
  end

  # The pod job enqueues the debounced refreshes in turn: run until nothing is left.
  def drain_jobs
    5.times { enqueued_jobs.empty? ? break : perform_enqueued_jobs }
  end

  def sign_in_organizer
    post session_path,
         params: { session: { email_address: users(:organizer_user).email_address, password: "password123" } }
  end
end
