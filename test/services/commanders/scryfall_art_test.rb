# frozen_string_literal: true

require "test_helper"

module Commanders
  class ScryfallArtTest < ActiveSupport::TestCase
    def stub_card(part, name:, artist:, art:, colors: [])
      stub_request(:get, "https://api.scryfall.com/cards/search")
        .with(query: { q: %(name:"#{part}" is:commander legal:commander), order: "edhrec" })
        .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                   body: { data: [{ name: name, artist: artist, color_identity: colors,
                                    image_uris: { art_crop: art } }] }.to_json)
    end

    def stub_none(part)
      stub_request(:get, "https://api.scryfall.com/cards/search")
        .with(query: { q: %(name:"#{part}" is:commander legal:commander), order: "edhrec" })
        .to_return(status: 404, body: { object: "error" }.to_json)
    end

    test "a short name finds the most played commander with that name" do
      stub_card("Kinnan", name: "Kinnan, Bonder Prodigy", artist: "Jason Rainville", art: "https://img/kinnan.jpg")

      assert_equal({ card_names: ["Kinnan, Bonder Prodigy"], art_urls: ["https://img/kinnan.jpg"],
                     artists: ["Jason Rainville"], colors: [] }, ScryfallArt.call("Kinnan"))
    end

    test "partners are looked up one by one and kept together" do
      stub_card("Kraum", name: "Kraum, Ludevic's Opus", artist: "Aaron Miller", art: "https://img/kraum.jpg")
      stub_card("Tymna", name: "Tymna the Weaver", artist: "Winona Nelson", art: "https://img/tymna.jpg")

      ["Kraum / Tymna", "Kraum+Tymna", "Kraum // Tymna", "Kraum & Tymna"].each do |typed|
        assert_equal ["https://img/kraum.jpg", "https://img/tymna.jpg"], ScryfallArt.call(typed)[:art_urls], typed
      end
    end

    test "the colours are the partners' colour identities together, in W U B R G order" do
      stub_card("Kraum", name: "Kraum, Ludevic's Opus", artist: "Aaron Miller", art: "https://img/kraum.jpg",
                         colors: %w[R U])
      stub_card("Tymna", name: "Tymna the Weaver", artist: "Winona Nelson", art: "https://img/tymna.jpg",
                         colors: %w[B W])

      assert_equal %w[W U B R], ScryfallArt.call("Kraum / Tymna")[:colors]
    end

    test "a nickname Scryfall does not know is nil" do
      stub_none("Blue Farm")

      assert_nil ScryfallArt.call("Blue Farm")
    end

    test "a server error raises, so the lookup is tried again later" do
      stub_request(:get, /api.scryfall.com/).to_return(status: 503)

      assert_raises(Net::HTTPFatalError) { ScryfallArt.call("Kinnan") }
    end
  end
end
