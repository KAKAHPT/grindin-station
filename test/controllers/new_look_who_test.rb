# frozen_string_literal: true

require "test_helper"

# The new look (owner's picks, 2026-12-12): every list of players (standings, pods, My table, the organizer's
# tables) shows each player as one block: the picture (or the initial), the seat as a badge on its corner where there
# is a seat, the name, the pronoun tag and the commander under the name (public pages only with the organizer's
# setting; staff always).
class NewLookWhoTest < ActionDispatch::IntegrationTest
  setup do
    @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    @round = @tournament.rounds.create!(type: SwissRound, number: 1)
    @round.update!(published: true, started_at: Time.current)
    @pod = @round.pods.order(:number).first
    @seating = @pod.seatings.order(:order).second
    @star = @seating.event_participant
    @star.player.user.update!(pronouns: "they_them")
    @star.player.user.avatar.attach(io: file_fixture("cover1.jpg").open, filename: "a.jpg", content_type: "image/jpeg")
    @star.update_columns(commander: "Kinnan, Bonder Prodigy") # rubocop:disable Rails/SkipsModelValidations
  end

  test "pairings: picture, seat badge, pronoun; the commander only with the setting" do
    get play_pairings_path(@tournament.slug)

    row = css_select("article[data-pairing-table] li[data-participant-id='#{@star.id}']").first

    assert_who row, seat: @seating.order, picture: true
    assert_empty row.css("[data-commander]")

    @tournament.update!(show_commanders_in_standings: true)
    get play_pairings_path(@tournament.slug)

    assert_select "li[data-participant-id='#{@star.id}'] [data-commander]", text: "Kinnan, Bonder Prodigy"
  end

  test "a player without a picture shows their initial, without pronouns no tag" do
    other = @pod.seatings.order(:order).first.event_participant
    get play_pairings_path(@tournament.slug)

    assert_select "li[data-participant-id='#{other.id}'] [data-who-initial='#{other.name.first.upcase}']"
    assert_select "li[data-participant-id='#{other.id}'] [data-pronouns]", count: 0
  end

  test "standings: picture, pronoun and the commander only with the setting; no seat badge" do
    @tournament.update!(show_commanders_in_standings: true)
    get play_standings_path(@tournament.slug)

    row = css_select("tr##{ActionView::RecordIdentifier.dom_id(@star)}").first

    assert_who row, seat: nil, picture: true
    assert_equal "Kinnan, Bonder Prodigy", row.css("[data-commander]").text.strip
  end

  test "My table: the pod card with badges, pronoun and You" do
    sign_in(@star)
    get play_me_path(@tournament.slug)

    row = css_select("#my_table li[data-me]").first

    assert_who row, seat: @seating.order, picture: true
    assert_select "#my_table li[data-me] [data-you]"
  end

  test "organizer round page and Judge Center: the block, the commander always" do
    post session_path,
         params: { session: { email_address: users(:organizer_user).email_address, password: "password123" } }

    get organizer_tournament_round_path(@tournament, @round)

    row = "#pod_#{@pod.id}_state li[data-name='#{@star.name}']"

    assert_who css_select(row).first, seat: @seating.order, picture: true
    assert_select "#{row} [data-commander]", text: "Kinnan, Bonder Prodigy"

    get organizer_tournament_judge_calls_path(@tournament)

    seat = css_select("[data-judge-seat]").find { |node| node.text.include?(@star.name) }

    assert_who seat, seat: @seating.order, picture: true
    assert_equal "Kinnan, Bonder Prodigy", seat.css("[data-commander]").text.strip
  end

  test "league: standings, the table card and the desk show the block" do
    league = LeagueBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    players = league.event_participants.order(:created_at).to_a
    players.first.player.user.update!(pronouns: "she_her")
    LeagueBuilder.fill_table!(league, players.first(4))

    get league_path(league, tab: "standings")

    assert_select "[data-league-row='#{players.first.id}'] [data-pronouns]", text: "she/her"

    get league_path(league, tab: "tables")

    assert_select "article.game-card li [data-who] [data-seat-badge]", minimum: 4

    post session_path,
         params: { session: { email_address: users(:organizer_user).email_address, password: "password123" } }
    get organizer_league_path(league)

    assert_select "[data-pending-table] li[data-seat] [data-who] [data-seat-badge]", count: 4
    assert_select "[data-pending-table] li[data-seat] [data-pronouns]", text: "she/her"
  end

  private

  def assert_who(node, seat:, picture:)
    assert node, "row not found"
    who = node.css("[data-who]").first

    assert who, "no player block in #{node.to_html.first(300)}"
    assert_equal picture, who.css("img[data-who-pic]").any?
    assert_equal seat.to_s, text_of(who, "[data-seat-badge]")
    assert_equal "they/them", text_of(who, "[data-pronouns]")
  end

  def text_of(node, selector) = node.css(selector).text.strip

  def sign_in(participant)
    user = participant.player.user
    user.update!(password: "password123")
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end
end
