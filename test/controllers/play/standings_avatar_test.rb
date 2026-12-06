# frozen_string_literal: true

require "test_helper"

module Play
  # The public standings show a player's picture before the name when the account has one.
  class StandingsAvatarTest < ActionDispatch::IntegrationTest
    setup do
      @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: :swiss)
      @pictured = @tournament.event_participants.find { |participant| participant.player.user }
    end

    # Owner, 2026-12-06: an empty slot left a hole before the name; the others show their initial in a disc of the
    # picture's size, so the names stay aligned and no row has a gap.
    test "a player with a picture shows it; the others show their initial in the same slot" do
      @pictured.player.user.avatar.attach(io: file_fixture("cover1.jpg").open, filename: "a.jpg",
                                          content_type: "image/jpeg")
      get play_standings_path(@tournament.slug)

      assert_response :success
      assert_select "tr##{dom_id(@pictured)} img[data-standings-avatar]", 1
      assert_select "img[data-standings-avatar]", 1
      assert_select "tbody tr th span.size-5[aria-hidden]", 3
      others = @tournament.event_participants.reject { |participant| participant == @pictured }
      assert_equal others.map { |participant| participant.name.first.upcase }.sort,
                   css_select("tbody tr th span.size-5[data-standings-initial]").map { |disc| disc.text.strip }.sort
    end

    test "on a phone the rank header is a # in a narrow column; wider screens read the full word" do
      get play_standings_path(@tournament.slug)

      assert_select "thead th:first-child.w-9"
      assert_select "thead th:first-child.w-12", 0
      assert_select "thead th:first-child span[aria-hidden]", text: "#"
      assert_select "thead th:first-child[aria-label=?] span.hidden", I18n.t("standings.columns.rank"),
                    text: I18n.t("standings.columns.rank")
    end

    test "no picture slot at all while nobody has a picture" do
      get play_standings_path(@tournament.slug)

      assert_response :success
      assert_select "img[data-standings-avatar]", 0
      assert_select "tbody tr th span.size-5[aria-hidden]", 0
    end
  end
end
