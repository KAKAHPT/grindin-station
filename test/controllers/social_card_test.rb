# frozen_string_literal: true

require "test_helper"

# The card a pasted link turns into on Discord, WhatsApp and the social networks (owner, 2026-12-21: a league's link
# showed no picture). Every page has one; an event's page shows its own banner, name and "date · place · format", a
# circuit's its banner, and anything without a picture the site's own (og.jpg).
class SocialCardTest < ActionDispatch::IntegrationTest
  setup do
    @league = leagues(:standard_league)
    @tournament = events(:medium_tournament)
  end

  def attach_cover(record, name = :cover)
    record.public_send(name).attach(io: Rails.root.join("test/fixtures/files/cover1.jpg").open, filename: "cover1.jpg",
                                    content_type: "image/jpeg")
  end

  def og(property) = css_select("meta[property='og:#{property}']").first&.[]("content")

  test "a league's link shows its banner, its name and when and where" do
    @league.update!(address: "Rua Augusta 1, Lisboa")
    attach_cover(@league)

    get league_path(@league.slug)

    assert_match %r{\Ahttp://www\.example\.com/rails/active_storage/representations/proxy/}, og("image")
    assert_equal "1200", og("image:width")
    assert_includes og("title"), @league.name
    assert_includes og("description"), "Lisboa"
    assert_equal "http://www.example.com/leagues/#{@league.slug}", og("url")
    assert_select "meta[name='twitter:card'][content='summary_large_image']"
    get og("image")
    assert_response :success
    assert_equal "image/jpeg", response.media_type
    picture = Vips::Image.new_from_buffer(response.body, "")
    assert_equal [1200, 630], [picture.width, picture.height]
  end

  test "a league without a banner shows the site's picture" do
    get league_path(@league.slug)

    assert_equal "http://www.example.com#{SocialCardHelper::SITE_PICTURE}", og("image")
  end

  test "a tournament's pages show its banner" do
    attach_cover(@tournament)

    get play_event_path(@tournament.slug)

    assert_match %r{/rails/active_storage/representations/proxy/}, og("image")
    assert_includes og("title"), @tournament.name
  end

  test "a list page shows the site's card" do
    get events_path

    assert_equal "http://www.example.com#{SocialCardHelper::SITE_PICTURE}", og("image")
    assert_predicate og("title"), :present?
  end

  test "a circuit's link shows its banner" do
    circuit = circuits(:standard_circuit)
    attach_cover(circuit, :banner)

    get circuit_path(circuit)

    assert_match %r{/rails/active_storage/representations/proxy/}, og("image")
    assert_includes og("title"), circuit.name
  end
end
