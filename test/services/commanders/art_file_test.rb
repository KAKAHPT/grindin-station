# frozen_string_literal: true

require "test_helper"

# The result picture fetches a commander's art only from Scryfall's image host, once, and gives up quietly.
class CommandersArtFileTest < ActiveSupport::TestCase
  ART = "https://cards.scryfall.io/art_crop/front/n/a/najeela.jpg"

  test "Scryfall's art is fetched once and kept" do
    stub = stub_request(:get, ART).to_return(status: 200, body: "jpeg-bytes")

    with_memory_cache { 2.times { assert_equal "jpeg-bytes", Commanders::ArtFile.bytes(ART) } }
    assert_requested stub, times: 1
  end

  test "any other address, a refusal, a timeout or an oversized answer gives nothing" do
    stub_request(:get, ART).to_return(status: 404).then.to_timeout.then
      .to_return(status: 200, body: "x" * (Commanders::ArtFile::MAX_BYTES + 1))

    with_memory_cache { 3.times { assert_nil Commanders::ArtFile.bytes(ART) } }
    ["http://cards.scryfall.io/a.jpg", "https://evil.example/a.jpg", "https://cards.scryfall.io.evil.example/a.jpg",
     "not a url", nil].each { |url| assert_nil Commanders::ArtFile.bytes(url) }
  end

  private

  # The test cache is a null store; keeping the art once needs a real one.
  def with_memory_cache
    original = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    yield
  ensure
    Rails.cache = original
  end
end
