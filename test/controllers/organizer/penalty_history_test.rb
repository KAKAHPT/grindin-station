# frozen_string_literal: true

require "test_helper"

module Organizer
  # A player's penalties in other events, on the sheet the judges open: only while the organizer has it on.
  class PenaltyHistoryTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
    setup do
      @event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      @participant = @event.event_participants.first
      @before = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: :finished)
      @before.update!(name: "Lisbon Cup")
      @old = penalty(@before, @participant.player)
      @judge = User.create!(name: "Jo Judge", email_address: "judge-#{SecureRandom.hex(3)}@example.com",
                            password: "password123")
      EventStaff.create!(event: @event, user: @judge, role: "judge")
    end

    test "off at first: a judge is told who can turn it on and learns nothing of the other events" do
      assert_not @event.show_penalty_history
      sign_in_as(@judge)
      get sheet

      assert_select "[data-penalty-history=off]", text: /organizer can turn them on/
      assert_select "[data-penalty-history=off] a", count: 0
      assert_select "[data-past-penalty]", count: 0
      assert_no_match(/Lisbon Cup|Tardiness/, response.body)
    end

    test "off reads the same for a player with no other penalty" do
      sign_in_as(@judge)
      get sheet
      with_one = css_select("[data-penalty-history]").to_s
      @old.destroy!
      get sheet

      assert_equal with_one, css_select("[data-penalty-history]").to_s
    end

    test "off, the organizer gets the way to Settings" do
      sign_in_as(users(:organizer_user))
      get sheet

      settings = edit_organizer_tournament_path(@event)
      assert_select "[data-penalty-history=off] a[href='#{settings}'][data-turbo-frame=_top]"
    end

    test "on: the penalty, what for, the event and its date, never the text nor who gave it" do
      @event.update!(show_penalty_history: true)
      sign_in_as(@judge)
      get sheet

      assert_select "[data-past-penalty]", count: 1 do |rows|
        assert_match(/Game loss.*Tardiness/m, rows.first.text)
        assert_match(/Lisbon Cup.*#{@before.start_time.year}/m, rows.first.text)
      end
      assert_no_match(/Late by ten minutes/, response.body)
      assert_no_match(/#{Regexp.escape(users(:organizer_user).name)}/, css_select("[data-past-penalty]").to_s)
    end

    test "on: this event's own penalties stay in their own list, and nobody else's are shown" do
      @event.update!(show_penalty_history: true)
      penalty(@event, @participant.player)
      other = @event.event_participants.second
      sign_in_as(@judge)
      get sheet
      assert_select "[data-sheet-penalty]", count: 1
      assert_select "[data-past-penalty]", count: 1

      get sheet(other)
      assert_select "[data-past-penalty]", count: 0
      assert_select "[data-penalty-history=on]", text: /None/
    end

    test "on: nothing for a player the staff put in by name, nor before the event is public, history or not" do
      @event.update!(show_penalty_history: true)
      sign_in_as(users(:organizer_user))
      [-> { @participant.update!(added_by_organizer: true) },
       lambda {
         @participant.update!(added_by_organizer: false)
         Tournament.find(@event.id).update_columns(state: "draft") # rubocop:disable Rails/SkipsModelValidations
       }].each do |change|
        change.call
        get sheet
        assert_select "[data-past-penalty]", count: 0
        assert_select "[data-penalty-history=not_theirs]", text: /added by the staff/
        assert_no_match(/Lisbon Cup/, response.body)
      end
    end

    test "on: a removed account's penalties are not gathered" do
      @event.update!(show_penalty_history: true)
      Accounts::Anonymize.call(user: @participant.player.user)
      sign_in_as(@judge)
      get sheet

      assert_select "[data-past-penalty]", count: 0
    end

    test "on: the day is the one it was at the other event" do
      @event.update!(show_penalty_history: true)
      Tournament.find(@before.id).update_columns(time_zone: "America/Sao_Paulo") # rubocop:disable Rails/SkipsModelValidations
      @old.update_columns(created_at: Time.utc(2026, 12, 13, 0, 30)) # rubocop:disable Rails/SkipsModelValidations
      sign_in_as(@judge)
      get sheet

      assert_match(/12 Dec 2026/, css_select("[data-past-penalty]").sole.text)
    end

    test "events that are off the site, canceled or still a draft are left out" do
      @event.update!(show_penalty_history: true)
      sign_in_as(@judge)
      [{ hidden_by_admin: true }, { state: "canceled" }, { state: "draft" }].each do |off|
        Tournament.find(@before.id).update_columns(off) # rubocop:disable Rails/SkipsModelValidations
        get sheet
        assert_select "[data-past-penalty]", { count: 0 }, off.to_s
        Tournament.find(@before.id).update_columns(hidden_by_admin: false, state: "finished") # rubocop:disable Rails/SkipsModelValidations
      end
      get sheet
      assert_select "[data-past-penalty]", count: 1
    end

    test "the organizer turns it on in Settings; a judge cannot" do
      sign_in_as(@judge)
      patch organizer_tournament_path(@event), params: { tournament: { show_penalty_history: "1" } }
      assert_not @event.reload.show_penalty_history

      sign_in_as(users(:organizer_user))
      get edit_organizer_tournament_path(@event)
      assert_select "input[type=checkbox][name='tournament[show_penalty_history]']:not([checked])"
      patch organizer_tournament_path(@event), params: { tournament: { show_penalty_history: "1" } }
      assert @event.reload.show_penalty_history
    end

    test "a league has the same switch" do
      league = League.create!(name: "Liga", event_organizer: event_organizers(:standard_organizer),
                              start_time: 1.day.from_now, end_time: 30.days.from_now)
      sign_in_as(users(:organizer_user))
      get organizer_league_path(league, tab: "edit")
      assert_select "input[type=checkbox][name='league[show_penalty_history]']"
      patch organizer_league_path(league), params: { league: { show_penalty_history: "1" } }
      assert league.reload.show_penalty_history
    end

    private

    def sign_in_as(user)
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end

    def sheet(participant = @participant)
      organizer_tournament_judge_sheet_path(@event, participant, tab: "penalties")
    end

    def penalty(event, player)
      Infraction.create!(event: event, player: player, kind: "tournament_errors", category: "tardiness",
                         penalty: "game_loss", description: "Late by ten minutes", given_by: users(:organizer_user))
    end
  end
end
