# frozen_string_literal: true

require "test_helper"

class CommanderArtTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  def art(name_key, urls:, looked_up_at: Time.current, colors: [])
    CommanderArt.create!(name_key: name_key, card_names: urls.map { "Card" }, artists: urls.map { "Artist" },
                         art_urls: urls, looked_up_at: looked_up_at, colors: colors)
  end

  test "known names answer their art, ignoring case and spaces; unknown ones are queued once" do
    kinnan = art("kinnan", urls: ["https://img/kinnan.jpg"])

    arts = nil
    assert_enqueued_jobs(1, only: Commanders::LookupArtJob) { arts = CommanderArt.for([" KINNAN ", "Sisay", nil]) }

    assert_equal({ " KINNAN " => kinnan.id, "Sisay" => nil }, arts.transform_values { |found| found&.id })
  end

  test "a name not found answers nil and is tried again only after a month" do
    art("blue farm", urls: [])
    assert_no_enqueued_jobs(only: Commanders::LookupArtJob) { assert_nil CommanderArt.for(["Blue Farm"])["Blue Farm"] }

    CommanderArt.find_by!(name_key: "blue farm").update!(looked_up_at: 31.days.ago)
    assert_enqueued_jobs(1, only: Commanders::LookupArtJob) { CommanderArt.for(["Blue Farm"]) }
  end

  test "an art found before colours were kept is looked up once more, for its colours" do
    art("kinnan", urls: ["https://img/kinnan.jpg"], colors: nil)

    assert_enqueued_jobs(1, only: Commanders::LookupArtJob) do
      assert CommanderArt.for(["Kinnan"])["Kinnan"], "its art still shows meanwhile"
    end
  end

  test "the credit names each card and its artist" do
    pair = CommanderArt.new(card_names: ["Kraum, Ludevic's Opus", "Tymna the Weaver"],
                            artists: ["Aaron Miller", "Winona Nelson"])

    assert_equal "Kraum, Ludevic's Opus · Art: Aaron Miller / Tymna the Weaver · Art: Winona Nelson", pair.credit
  end
end
