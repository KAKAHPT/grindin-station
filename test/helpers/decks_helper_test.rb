# frozen_string_literal: true

require "test_helper"

class DecksHelperTest < ActionView::TestCase
  test "deck_updated is green within seven days and orange after" do
    assert_includes deck_updated(2.days.ago), "deck-fresh"
    assert_includes deck_updated(8.days.ago), "deck-stale"
  end

  test "mana_symbols draws one image per colour" do
    assert_equal 4, mana_symbols("WUBR").scan("<img").size
    assert_equal 1, mana_symbols("C").scan("<img").size
  end

  test "commander art urls follow Scryfall's art_crop path" do
    urls = commander_art_urls({ "commander_scryfall_ids" => ["20e13fc2-c4dd-4875-be32-e04d954e658d"] })
    assert_equal ["https://cards.scryfall.io/art_crop/front/2/0/20e13fc2-c4dd-4875-be32-e04d954e658d.jpg"], urls
  end
end
