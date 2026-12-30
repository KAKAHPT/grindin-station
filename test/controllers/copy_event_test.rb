# frozen_string_literal: true

require "test_helper"

# "Copy event" (2026-12-22): a store that runs the same event every week gets the new event form filled in,
# on the next date. Only settings are copied, and only from the organizer's own events.
class CopyEventTest < ActionDispatch::IntegrationTest
  include Collaborators

  setup do
    @organizer = event_organizers(:standard_organizer)
    post session_path, params: { session: { email_address: @organizer.user.email_address, password: "password123" } }
    @event = TournamentBuilder.build(players: 4, organizer: @organizer, state: :finished)
    @event.update_columns(name: "Friday cEDH", start_time: Time.zone.local(2026, 12, 4, 19), # rubocop:disable Rails/SkipsModelValidations
                          end_time: Time.zone.local(2026, 12, 4, 23, 30), prizes: "Boosters", country: "PT",
                          participants_range: 0...33, points_draw: 2, swiss_rounds_count: 3, road_ticket_count: 2,
                          registration_opens_at: Time.zone.local(2026, 11, 30, 10), featured_requested: true)
  end

  def value(field) = css_select("[name='tournament[#{field}]']").last["value"]

  test "the form comes filled in, on the next same weekday and hour" do
    travel_to Time.zone.local(2026, 12, 22, 12) do
      get new_organizer_tournament_path(from: @event.id, locale: :en)

      assert_equal "Friday cEDH", value(:name)
      assert_equal "2026-12-25T19:00", value(:start_time).first(16)
      assert_equal "2026-12-25T23:30", value(:end_time).first(16)
      assert_equal %w[32 2], [value(:maximum_participants), value(:points_draw)]
      assert_select "textarea[name='tournament[prizes]']", text: "Boosters"
      assert_select "[data-copy-note]", text: /Friday cEDH/
    end
  end

  test "what belongs to that one event stays behind" do
    # A Tuesday: Monday's opening time is gone by, Friday's event is still to come.
    copy = travel_to(Time.zone.local(2026, 12, 22, 12)) { Events::Copy.build(@event.reload) }

    assert_nil copy.road_ticket_count
    assert_nil copy.registration_opens_at, "its shifted time went by"
    assert_not copy.featured_requested
    assert_empty copy.slug.to_s
    assert_predicate copy, :registration_open?
    assert_empty copy.event_participants
  end

  test "the numbers fixed at the start go back to the suggestion; an event not started keeps its own" do
    assert_equal 3, Events::Copy.build(@event.reload).swiss_rounds_count
    @event.rounds.create!(type: SwissRound, number: 1)
    assert_nil Events::Copy.build(@event.reload).swiss_rounds_count
  end

  test "an event with no limit, still to come, is copied a week later" do
    @event.update_columns(participants_range: 0..., start_time: 3.days.from_now, end_time: 4.days.from_now, # rubocop:disable Rails/SkipsModelValidations
                          registration_opens_at: 1.day.from_now)
    copy = Events::Copy.build(@event.reload)

    assert_predicate copy.maximum_participants, :infinite?
    assert_equal @event.start_time.advance(weeks: 1), copy.start_time
    assert_equal @event.registration_opens_at.advance(weeks: 1), copy.registration_opens_at
  end

  test "creating the copy brings the cover, and a new picture wins over it" do
    @event.cover.attach(io: file_fixture("cover1.jpg").open, filename: "cover.jpg", content_type: "image/jpeg")
    form = { name: "Friday cEDH", start_time: 2.weeks.from_now, end_time: 2.weeks.from_now + 5.hours,
             game_format: "commander" }
    post organizer_tournaments_path, params: { from: @event.id, tournament: form }

    made = Tournament.order(:created_at).last
    assert_equal @event.cover.blob, made.cover.blob
    assert_equal I18n.t("flash.notice.event_created"), flash[:notice]
    made.destroy!
    assert ActiveStorage::Blob.exists?(@event.cover.blob.id), "the first event keeps its picture"
  end

  test "a 1v1 event copied while 1v1 is paused starts as a plain cEDH tournament" do
    @event.update_columns(format: "one_v_one", game_format: "modern", match_games: 1, points_win: 3, points_draw: 1, # rubocop:disable Rails/SkipsModelValidations
                          points_bye: 3, top_cut_size: 8)
    travel_to Time.zone.local(2026, 12, 22, 12) do
      get new_organizer_tournament_path(from: @event.id)
      assert_select "select[name='tournament[game_format]'] option[selected][value=modern]"
      assert_equal "3", value(:points_win)

      Features.settings = Features.settings.merge(one_v_one: false)
      get new_organizer_tournament_path(from: @event.id)
      assert_equal ["Friday cEDH", "7", "7"], [value(:name), value(:points_win), value(:points_bye)]
      assert_select "select[name='tournament[game_format]'] option[selected][value=commander]"
      assert_select "[data-format-fields-target=matchGames][hidden]"
      assert_select "[data-format-fields-target=pairing]:not([hidden])"
    end
  ensure
    Features.settings = nil
  end

  test "another organizer's event is never copied" do
    @event.update_columns(event_organizer_id: other_organizer.id) # rubocop:disable Rails/SkipsModelValidations
    get new_organizer_tournament_path(from: @event.id, locale: :en)

    assert_response :success
    assert_select "[data-copy-note]", count: 0
    assert_select "[name='tournament[name]'][value]", count: 0
  end

  test "a league is copied too, and each desk and the dashboard offer it" do
    league = LeagueBuilder.build(players: 0, organizer: @organizer, starting_points: 800, max_games_per_week: 3)
    get new_organizer_league_path(from: league.id, locale: :en)
    assert_select "[name='league[starting_points]'][value='800']"
    assert_select "[name='league[max_games_per_week]'][value='3']"

    get organizer_league_path(league, locale: :en)
    assert_select "a[data-copy-event][href*=?]", "from=#{league.id}"
    get organizer_tournament_path(@event, locale: :en)
    assert_select "a[data-copy-event][href*=?]", "from=#{@event.id}"
    get organizer_root_path(locale: :en)
    assert_select "a[data-copy-event][href*=?]", "from=#{@event.id}"
  end

  test "someone on the Staff of another organizer's event has no Copy" do
    @event.update_columns(event_organizer_id: other_organizer.id) # rubocop:disable Rails/SkipsModelValidations
    @event.event_staff.create!(user: @organizer.user, role: "organizer")
    get organizer_tournament_path(@event, locale: :en)

    assert_response :success
    assert_select "a[data-copy-event]", count: 0
  end
end
