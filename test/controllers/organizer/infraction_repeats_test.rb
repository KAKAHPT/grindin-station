# frozen_string_literal: true

require "test_helper"

module Organizer
  # The penalty form says when the player already has one of the chosen category today: which, where the first was, who
  # gave it and what the guide says of the next.
  class InfractionRepeatsTest < ActionDispatch::IntegrationTest
    setup do
      @event = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
      @round = @event.rounds.create!(type: SwissRound, number: 1)
      @pod = @round.pods.order(:number).first
      @player = @pod.event_participants.first.player
      @judge = User.create!(name: "Miguel Sá", email_address: "miguel@example.com", password: "password123")
      EventStaff.create!(event: @event, user: @judge, role: "judge")
      post session_path, params: { session: { email_address: @judge.email_address, password: "password123" } }
    end

    test "nothing is said to a player with nothing in the event" do
      open_form

      assert_select "[data-repeat]", count: 0
    end

    test "a second Warning says so in three languages, with the change to the guide's penalty" do
      give("slow_play")
      { "en" => ["Second warning for slow play. The first was in round 1, given by Miguel Sá. The rule says game loss.",
                 "Change to game loss"],
        "pt" => ["Segundo aviso por jogo lento. O primeiro foi na ronda 1, dado por Miguel Sá. " \
                 "A regra diz derrota de jogo.", "Mudar para derrota de jogo"],
        "es" => ["Segundo aviso por juego lento. El primero fue en la ronda 1, dado por Miguel Sá. " \
                 "La regla dice pérdida de juego.", "Cambiar a pérdida de juego"] }.each do |locale, (line, button)|
        open_form(locale: locale)

        assert_equal [line], said("slow_play")
        assert_select "[data-repeat=slow_play] button[type=button]", text: button
      end
    end

    test "only the line of the chosen category shows, and only while the penalty is a Warning" do
      give("game_rule_violation")
      give("slow_play")
      open_form

      assert_select "[data-repeat=game_rule_violation]:not([hidden])", count: 1
      assert_select "[data-repeat=slow_play][hidden]", count: 1
      assert_equal ["Second warning for game rule violation. The first was in round 1, given by Miguel Sá."],
                   said("game_rule_violation")
      assert_select "[data-repeat=game_rule_violation] button", count: 0
    end

    test "what is not known is left out, a removed account's name too" do
      infraction = give("slow_play", given_by: nil)
      assert_line "The first was in round 1."
      infraction.update!(pod: nil)
      assert_line nil
      infraction.update!(given_by: @judge)
      assert_line "The first was given by Miguel Sá."
      judge = User.create!(name: "Gone", email_address: "gone@example.com", password: "password123",
                           anonymized_at: Time.current)
      infraction.update!(given_by: judge)
      assert_line nil
    end

    test "after the fifth the number is a number, and another penalty makes it a time" do
      5.times { give("slow_play") }
      open_form
      assert_match(/\AWarning number 6 for slow play\./, said("slow_play").sole)

      give("minor", penalty: "game_loss")
      open_form(locale: "pt")
      assert_equal ["Segunda vez por conduta antidesportiva menor. A primeira foi na ronda 1, dada por Miguel Sá."],
                   said("minor")
    end

    test "a cut table goes by the cut's name" do
      final = @event.rounds.create!(type: SwissRound, number: 2)
      give("slow_play", pod: final.pods.first)
      final.update_columns(type: "SingleEliminationRound") # rubocop:disable Rails/SkipsModelValidations
      open_form

      name = Round.find(final.id).display_name
      assert_match "The first was in the cut (#{name}), given by Miguel Sá.", said("slow_play").sole
    end

    test "a league's game goes by its number, and a form drawn again says it too" do
      league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      EventStaff.create!(event: league, user: @judge, role: "judge")
      pod = LeagueBuilder.fill_table!(league, league.event_participants.to_a)
      player = league.event_participants.first.player
      give("slow_play", event: league, pod: pod, player: player)
      get new_organizer_league_infraction_path(league, player_id: player.id)
      assert_match "The first was in game #{pod.round.number}, given by Miguel Sá.", said("slow_play").sole

      post organizer_league_infractions_path(league), params: {
        infraction: { player_id: player.id, kind: "tournament_errors", category: "slow_play", penalty: "warning",
                      description: "" }
      }
      assert_response :unprocessable_content
      assert_select "[data-repeat=slow_play]:not([hidden])", count: 1
    end

    private

    def open_form(**) = get(new_organizer_tournament_infraction_path(@event, player_id: @player.id, **))

    def said(category) = css_select("[data-repeat=#{category}] p").map { |line| line.text.squish }

    def assert_line(first)
      open_form
      assert_equal [["Second warning for slow play.", first, "The rule says game loss."].compact.join(" ")],
                   said("slow_play")
    end

    def give(category, penalty: "warning", **other)
      kind = Infraction.kinds.key(Infraction.categories[category] / 100 * 100)
      Infraction.create!(event: @event, player: @player, pod: @pod, kind: kind, category: category, penalty: penalty,
                         description: "x", given_by: @judge, **other)
    end
  end
end
