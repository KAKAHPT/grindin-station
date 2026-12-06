# frozen_string_literal: true

require "test_helper"

module Commanders
  class ScryfallListTest < ActiveSupport::TestCase
    FIRST = { q: "is:commander -is:digital", unique: "cards", order: "name" }.freeze

    def page(names, more: nil)
      { status: 200, headers: { "Content-Type" => "application/json" },
        body: { data: names.map { |name| { name: name } }, has_more: more.present?, next_page: more }.compact.to_json }
    end

    test "every page is read and a two-faced card is named by its front face" do
      stub_request(:get, "https://api.scryfall.com/cards/search").with(query: FIRST)
        .to_return(page(["Atraxa, Praetors' Voice", "Esika, God of the Tree // The Prismatic Bridge"],
                        more: "https://api.scryfall.com/cards/search?page=2&q=x"))
      stub_request(:get, "https://api.scryfall.com/cards/search").with(query: { page: "2", q: "x" })
        .to_return(page(["Tymna the Weaver", "Atraxa, Praetors' Voice"]))

      assert_equal ["Atraxa, Praetors' Voice", "Esika, God of the Tree", "Tymna the Weaver"], ScryfallList.call
    end

    test "a next page on another host is refused" do
      stub_request(:get, "https://api.scryfall.com/cards/search").with(query: FIRST)
        .to_return(page(["Tymna the Weaver"], more: "https://evil.example/cards/search?page=2"))

      assert_raises(ArgumentError) { ScryfallList.call }
    end

    test "an error answer raises" do
      stub_request(:get, "https://api.scryfall.com/cards/search").with(query: FIRST).to_return(status: 503)

      assert_raises(Net::HTTPExceptions) { ScryfallList.call }
    end
  end
end
