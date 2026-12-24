# frozen_string_literal: true

require "test_helper"

module StreamKit
  class LiveStateTest < ActiveSupport::TestCase # rubocop:disable Metrics/ClassLength
    include StreamKitTestHelper

    setup do
      @tournament = streamed_tournament
      @kit = stream_kit(event: @tournament)
      command(@kit, "take", number: 1)
      @seats = live(@kit)[:table][:seats].pluck(:id)
    end

    test "a round undone keeps the names on stream, never another round's players" do
      @tournament.rounds.first.destroy!
      state = live(@kit)

      assert_equal @seats, state[:table][:seats].pluck(:id)
      assert_equal "none", state[:clock][:kind]
      assert_not state[:table][:done]
    end

    test "players changed at the table: the new ones show at once, without the old life totals" do
      command(@kit, "life_on", on: true)
      first, second = @tournament.rounds.first.pods.order(:number).map { |pod| pod.seatings.order(:order).first }
      a, b = [first, second].map(&:event_participant_id)
      Seating.transaction do
        first.update!(event_participant_id: b)
        second.update!(event_participant_id: a)
      end

      assert_equal b, live(@kit)[:table][:seats].first[:id]
      assert_not live(@kit)[:table][:life_on]
    end

    test "the clock counts the table's extra time, stands still before the start and ends with the table" do
      pod = @tournament.rounds.first.pods.order(:number).first
      round = @tournament.rounds.first
      pod.update!(extra_time: 5)
      assert_equal StreamKit.ms(round.started_at) + ((@tournament.round_minutes + 5) * 60_000),
                   live(@kit)[:clock][:ends_at]
      round.update!(started_at: nil)
      assert_equal "still", live(@kit)[:clock][:kind]
      TournamentBuilder.play_round!(@tournament, winners: { 1 => 2 })
      state = live(@kit)
      assert_equal ["none", true, 3], [state[:clock][:kind], state[:table][:done], state[:table][:seats].find do |seat|
        seat[:winner]
      end[:seat]]
    end

    test "what the settings hide does not leave the server" do
      @tournament.event_participants.first.player.user.update!(country: "PT", visibility: "public")
      SaveBrand.call(kit: @kit,
                     attributes: { show_standing: false, show_flags: false,
                                   show_commanders: false, show_photos: false })
      command(@kit, "player", id: @seats.first, screen: "player")
      state = live(@kit)

      assert(state[:table][:seats].all? do |seat|
        seat.values_at(:rank, :points, :country, :commander, :photo).compact.empty?
      end)
      assert_nil state[:player][:won]
    end

    test "a profile that is not public: name, country and commander on every screen, nothing about how it goes" do
      id = @seats.first
      TournamentBuilder.play_round!(@tournament, winners: { 1 => 0, 2 => 0 })
      @tournament.rounds.first.update!(finished_at: Time.current)
      command(@kit, "player", id: id, screen: "player")
      assert_equal [1, 1], [live(@kit)[:player][:won], live(@kit)[:road].size]
      EventParticipant.find(id).player.user.update!(country: "PT", visibility: "private")

      state = live(@kit)
      shown = %i[id name country photo commander colors private]
      assert_empty state[:player].compact.keys - shown
      assert_equal "PT", state[:player][:country]
      assert_nil state[:road]
      row = state[:standings][:rows].find { |one| one[:id] == id }
      assert_empty row.compact.keys - [*shown, :on_table]
      assert_empty state[:table][:seats].first.compact.keys - [*shown, :seat, :life, :winner]
      assert_raises(Command::Refused) { command(@kit, "show", screen: "road") }
      assert_raises(Command::Refused) { command(@kit, "player", id: id, screen: "road") }
      command(@kit, "player", id: @seats.second, screen: "road")
      others = live(@kit)[:road].first[:others]
      assert_empty others.find { |one| one[:id] == id }.compact.keys - shown

      command(@kit, "take", number: 2)
      command(@kit, "player", id: @seats.second, screen: "road")
      hidden = live(@kit)[:road].first[:others].select { |one| one[:private] }
      assert_equal [{ private: true }], hidden
    end

    test "the bar does not tell the result of a private profile's table" do
      TournamentBuilder.play_round!(@tournament, winners: { 2 => 0 })
      winner = live(@kit)[:ticker]
      assert_equal 2, winner[:table]
      seat = @tournament.rounds.first.pods.find_by(number: 2).seatings.order(:order).first
      seat.event_participant.player.user.update!(visibility: "private")
      assert_not_equal winner[:winner], live(@kit)[:ticker]&.dig(:winner)
    end

    test "a table of three" do
      tournament = streamed_tournament(players: 7)
      kit = @kit.tap { |row| row.update!(event: tournament, state: {}, history: []) }
      three = tournament.rounds.first.pods.find { |pod| pod.seatings.size == 3 }
      command(kit, "take", number: three.number)

      assert_equal [1, 2, 3], live(kit)[:table][:seats].pluck(:seat)
    end

    test "no place and no standings before the first round is closed" do
      assert_nil live(@kit)[:standings]
      assert(live(@kit)[:table][:seats].none? { |seat| seat[:rank] })
      TournamentBuilder.play_round!(@tournament, winners: { 1 => 0, 2 => 1 })
      assert(live(@kit)[:table][:seats].all? { |seat| seat[:rank] })
    end

    test "with the old table still on stream, the other screens speak of the latest round" do
      TournamentBuilder.play_round!(@tournament, winners: { 1 => 0, 2 => 1 })
      @tournament.reload.rounds.create!(type: SwissRound, number: 2).update!(published: true, started_at: Time.current)
      state = live(@kit)

      assert_equal [1, 2], [state[:event][:round][:number], state[:event][:latest][:number]]
      assert_equal %w[none down], [state[:clock][:kind], state[:latest_clock][:kind]]
      assert(state[:standings][:rows].none? { |row| row[:on_table] })
    end

    test "standings, road and player come together, for a scene chosen by hand in OBS" do
      TournamentBuilder.play_round!(@tournament, winners: { 1 => 0, 2 => :draw })
      state = live(@kit)

      assert_equal 8, state[:standings][:rows].size
      assert_equal ["win"], state[:road].pluck(:result)
      assert_equal 7, state[:player][:points]
    end

    test "the top cut and its champion" do
      TournamentBuilder.play_round!(@tournament, winners: { 1 => 0, 2 => 1 })
      @tournament.update_columns(swiss_rounds_count: 1, top_cut_size: 4) # rubocop:disable Rails/SkipsModelValidations
      cut = @tournament.reload.rounds.create!(type: SingleEliminationRound, number: 2)
      cut.update!(published: true, started_at: Time.current)
      stage = live(@kit)[:cut][:stages].sole

      assert_equal [true, 4], [stage[:final], stage[:tables].sole[:seats].size]
      assert_nil live(@kit)[:champion]
      winner = cut.pods.first.seatings.order(:order).first.event_participant
      cut.pods.first.seatings.each do |seat|
        result = seat.event_participant_id == winner.id ? Win : Eliminated
        result.create!(round: cut, event_participant_id: seat.event_participant_id)
      end
      cut.update_columns(finished_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      assert_equal winner.id, live(@kit)[:champion][:id]
    end

    test "the practice event answers the same questions" do
      kit = @kit.tap { |row| row.update!(event: nil, practice: true, state: {}, history: []) }
      real = live(@kit.tap { |row| row.update!(event: @tournament, practice: false) }).keys
      kit.update!(event: nil, practice: true)
      command(kit, "take", number: 2)

      assert_equal real, live(kit).keys
      assert_equal "Marta Reis", live(kit)[:table][:seats].first[:name]
      assert_equal Facts.for(@tournament).keys.sort, Practice.facts.keys.sort
    end
  end
end
