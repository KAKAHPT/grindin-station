# frozen_string_literal: true

require "test_helper"
require "vips"

# The pictures Grindin draws for Discord: a game's result (the winner's commander art, VICTORY, the four players
# and their points) and a player's /me card. 1040 px wide PNGs, never an e-mail.
class DiscordPicturesTest < ActiveSupport::TestCase
  include DiscordLeague

  ART = "https://cards.scryfall.io/art_crop/front/n/a/najeela.jpg"

  setup do
    @league = discord_league
    @players = @league.event_participants.order(:created_at).to_a
    @pod = LeagueBuilder.fill_table!(@league, @players.first(4))
    @winner = @pod.seatings.first.event_participant
  end

  test "the result names the winner, the points won, the new place and the four players' changes" do
    win!

    picture = Discord::Pictures::Result.new(@pod)
    svg = picture.svg

    assert_includes svg, I18n.t("discord.pictures.victory")
    assert_includes svg, ERB::Util.html_escape(@winner.name)
    assert_includes svg, "+300"
    assert_includes svg, I18n.t("discord.pictures.now", place: 1, ordinal: "1st")
    @pod.seatings.map(&:event_participant).each do |seated|
      assert_includes svg, ERB::Util.html_escape(seated.name)
    end
    assert_equal 3, svg.scan("−100").size
    assert_no_match(/@example\.com/, svg)
    assert_png picture.png
  end

  test "the winner's registered commander lends its art; a failing art falls back to the plain background" do
    @winner.update_column(:commander, "Najeela, the Blade-Blossom") # rubocop:disable Rails/SkipsModelValidations
    CommanderArt.create!(name_key: "najeela, the blade-blossom", art_urls: [ART],
                         card_names: ["Najeela, the Blade-Blossom"], artists: ["Pete Venters"],
                         colors: %w[W U B R G], looked_up_at: Time.current)
    win!
    stub_request(:get, ART).to_return(status: 200, body: jpeg, headers: { "Content-Type" => "image/jpeg" })

    svg = Discord::Pictures::Result.new(@pod).svg
    assert_includes svg, 'data-background="art"'
    assert_includes svg, "NAJEELA, THE BLADE-BLOSSOM"

    stub_request(:get, ART).to_timeout
    picture = Discord::Pictures::Result.new(@pod)
    assert_includes picture.svg, 'data-background="plain"'
    assert_png picture.png
  end

  test "without a registered commander the league's cover is the background" do
    @league.cover.attach(io: StringIO.new(jpeg), filename: "cover.jpg", content_type: "image/jpeg")
    win!

    assert_includes Discord::Pictures::Result.new(@pod).svg, 'data-background="cover"'
  end

  test "a draw has no winner and says so" do
    Results::Apply.call(pod: @pod, type: "Draw")

    svg = Discord::Pictures::Result.new(@pod.reload).svg

    assert_includes svg, I18n.t("discord.pictures.draw")
    assert_not_includes svg, I18n.t("discord.pictures.victory")
  end

  test "the player's card holds place, points, record, win rate, games and the distance to the cut" do
    win!

    picture = Discord::Pictures::Player.new(@winner.reload)
    svg = picture.svg

    assert_includes svg, ">1st<"
    assert_includes svg, I18n.t("discord.pictures.of_count", count: 5, name: @winner.name)
    %w[1,300 1-0-0 100%].each { |figure| assert_includes svg, ">#{figure}<" }
    %w[points record win_rate games].each { |kpi| assert_includes svg, I18n.t("discord.pictures.kpi.#{kpi}") }
    assert_includes svg, I18n.t("discord.pictures.cut_games", played: 1, needed: 10)
    assert_includes svg, I18n.t("discord.pictures.in_cut", size: 16)
    assert_no_match(/@example\.com/, svg)
    assert_png picture.png

    behind = Discord::Pictures::Player.new(@players[4].reload).svg
    assert_includes behind, I18n.t("discord.pictures.in_cut", size: 16)
  end

  test "a player outside the cut sees how far the last place in it is" do
    @league.update_column(:top_cut_size, 2) # rubocop:disable Rails/SkipsModelValidations
    win!

    svg = Discord::Pictures::Player.new(@pod.seatings.last.event_participant.reload).svg

    assert_includes svg, I18n.t("discord.pictures.to_cut", size: 2, score: "1,000", away: "100")
  end

  test "uploads stay guarded: an SVG file never loads, and only JPEG, PNG or WebP go into a picture" do
    win!
    Discord::Pictures::Result.new(@pod).png
    svg = %(<svg xmlns="http://www.w3.org/2000/svg" width="4" height="4"/>)

    Tempfile.create(["upload", ".svg"]) do |file|
      file.write(svg)
      file.flush
      assert_raises(Vips::Error) { Vips::Image.new_from_file(file.path) }
    end
    assert_nil Discord::Pictures::Render.data_uri(svg, 10, 10)
    assert_match(%r{\Adata:image/jpeg;base64,}, Discord::Pictures::Render.data_uri(jpeg, 10, 10))
  end

  private

  def win!
    Results::Apply.call(pod: @pod, type: "Win", winner: @winner)
    @pod.reload
  end

  def jpeg = Vips::Image.black(60, 40).add(90).jpegsave_buffer

  def assert_png(bytes)
    assert_equal "\x89PNG".b, bytes.byteslice(0, 4)
    assert_equal 1040, Vips::Image.new_from_buffer(bytes, "").width
  end
end
