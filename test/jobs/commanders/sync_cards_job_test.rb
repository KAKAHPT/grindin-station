# frozen_string_literal: true

require "test_helper"

module Commanders
  class SyncCardsJobTest < ActiveJob::TestCase
    def with_list(names)
      stub_request(:get, "https://api.scryfall.com/cards/search")
        .with(query: { q: "is:commander -is:digital", unique: "cards", order: "name" })
        .to_return(status: 200, body: { data: names.map { |name| { name: name } }, has_more: false }.to_json)
      yield
    end

    test "new names are added, known ones kept once and nothing is removed" do
      CommanderCard.create!(name: "Tymna the Weaver")
      CommanderCard.create!(name: "An Old Card")

      with_list(["Tymna the Weaver", "Kraum, Ludevic's Opus", "Séance Board"]) { SyncCardsJob.perform_now(minimum: 2) }

      assert_equal ["An Old Card", "Kraum, Ludevic's Opus", "Séance Board", "Tymna the Weaver"],
                   CommanderCard.order(:name).pluck(:name)
      assert_equal "seance board", CommanderCard.find_by!(name: "Séance Board").name_key
    end

    test "a short answer is not trusted" do
      with_list(["Tymna the Weaver"]) { SyncCardsJob.perform_now }

      assert_equal 0, CommanderCard.count
    end
  end
end
