# frozen_string_literal: true

require "test_helper"

# What the lock screen says (2026-12-22).
class PushNoticeTest < ActiveSupport::TestCase
  setup do
    @event = TournamentBuilder.build(players: 5, organizer: event_organizers(:standard_organizer), state: :swiss)
    @event.update_columns(name: "Lisbon Open", uneven_field: "byes") # rubocop:disable Rails/SkipsModelValidations
    @round = @event.rounds.create!(type: SwissRound, number: 1)
    @round.update!(published: true)
  end

  def notice(kind, subject, user, locale = "en")
    Push::Notice.for(Notification.create!(user: user, kind: kind, subject: subject), locale)
  end

  test "a round names the table and the seat, in the device's language" do
    seating = @round.seatings.first
    user = seating.event_participant.player.user
    words = notice("round_published", @round, user)
    assert_equal "Round 1 · Table #{seating.pod.number}", words[:title]
    assert_equal "Seat #{seating.order} · Lisbon Open", words[:body]
    assert_equal "/t/#{@event.slug}/me?locale=en", words[:url]
    assert_equal "Ronda 1 · Mesa #{seating.pod.number}", notice("round_published", @round, user, "pt")[:title]
    assert_equal "round-#{@event.id}", words[:tag]
  end

  test "a 1v1 table has no seats to name" do
    event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: :swiss,
                                    format: "one_v_one")
    event.update_columns(name: "Lisbon Duels") # rubocop:disable Rails/SkipsModelValidations
    round = event.rounds.create!(type: SwissRound, number: 1)
    round.update!(published: true)
    seating = round.seatings.first
    words = notice("round_published", round, seating.event_participant.player.user)
    assert_equal ["Round 1 · Table #{seating.pod.number}", "Lisbon Duels"], words.values_at(:title, :body)
  end

  test "a bye says so" do
    user = @round.byes.first.event_participant.player.user
    assert_equal ["Round 1", "You have a bye this round · Lisbon Open"],
                 notice("round_published", @round, user).values_at(:title, :body)
  end

  test "a league's cut round opens the player's own table on the league page" do
    league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), min_games_for_cut: 1,
                                 top_cut_size: 4)
    players = league.event_participants.order(:created_at).to_a
    Results::Apply.call(pod: LeagueBuilder.fill_table!(league, players), type: "Win", winner: players.first)
    Leagues::Lifecycle.close(league, by: nil)
    Leagues::Lifecycle.make_cut(league.reload, by: nil)

    words = notice("round_published", LeagueCutRound.find_by!(event: league), players.first.player.user)
    assert_equal "/leagues/#{league.slug}?locale=en&tab=mine", words[:url]
  end

  test "messages, calls and places on the list" do
    owner = @event.event_organizer.user
    message = @event.event_messages.create!(user: owner, body: "Lunch until 14:00")
    assert_equal ["Lisbon Open", "Lunch until 14:00"],
                 notice("event_message", message, owner).values_at(:title, :body)
    assert_equal "#{owner.name} to the team: Lunch until 14:00", notice("staff_message", message, owner)[:body]

    pod = @round.pods.first
    call = @event.judge_calls.create!(pod: pod, participant: pod.event_participants.first, reason: "Rules")
    assert_equal "A judge was called at table #{pod.number}.", notice("judge_call", call, owner)[:body]
    assert_match(%r{\A/organizer/tournaments/.*/judge_calls}, notice("judge_call", call, owner)[:url])
    assert_includes notice("result_contested", call, owner)[:body], "A judge is on the way."
    assert_equal "/t/#{@event.slug}?locale=en", notice("waitlist_promoted", @event, owner)[:url]
  end

  test "a table without its result asks its players for it and opens their table" do
    pod = @round.pods.first
    words = notice("table_result_missing", pod, pod.users.first, "pt")

    assert_equal ["Lisbon Open", "Falta o resultado da tua mesa #{pod.number}.", "/t/#{@event.slug}/me?locale=pt"],
                 words.values_at(:title, :body, :url)
    assert_equal 30.minutes, Push::KINDS.fetch("table_result_missing")
  end

  test "a judge asked for their decision reads the table and opens the Judge Center" do
    pod = @round.pods.first
    call = @event.judge_calls.create!(pod: pod, reason: "Rules")
    words = notice("head_judge_asked", call, users(:organizer_user), "pt")

    assert_equal ["Lisbon Open", "Um juiz pede a tua decisão na mesa #{pod.number}."], words.values_at(:title, :body)
    assert_match(%r{\A/organizer/tournaments/.*/judge_calls\?locale=pt\z}, words[:url])
    call.update_columns(pod_id: nil) # rubocop:disable Rails/SkipsModelValidations
    assert_equal "A judge asks for your decision at Lisbon Open.",
                 notice("head_judge_asked", call.reload, users(:organizer_user))[:body]
    assert_equal 30.minutes, Push::KINDS.fetch("head_judge_asked")
  end

  test "a notice from the site's admins says it whole, in the device's language, with the site's name over it" do
    announcement = Announcement.create!(place: "bell", audience: "everyone", body_en: "Down at 23:00",
                                        body_pt: "Parado às 23:00")
    words = notice("announcement", announcement, users(:player_one), "pt")
    assert_equal ["Grindin Station", "Parado às 23:00", "/notifications?locale=pt"],
                 words.values_at(:title, :body, :url)
  end

  test "every kind that is pushed has its words, and a notice about nothing left is none" do
    subject = @round.pods.first
    (Push::KINDS.keys - %w[round_published event_message staff_message announcement]).each do |kind|
      body = notice(kind, subject, users(:player_one))[:body]
      assert_no_match(/translation missing|%\{/i, body, kind)
    end
    gone = Notification.create!(user: users(:player_one), kind: "round_published", subject: @round)
    @round.destroy!
    assert_nil Push::Notice.for(Notification.find_by(id: gone.id) || Notification.new(kind: "round_published"), "en")
  end
end
