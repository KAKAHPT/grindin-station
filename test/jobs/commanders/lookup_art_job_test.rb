# frozen_string_literal: true

require "test_helper"

module Commanders
  class LookupArtJobTest < ActiveJob::TestCase
    def stub_search(status:, body:)
      stub_request(:get, %r{api.scryfall.com/cards/search}).to_return(status: status, body: body.to_json)
    end

    test "keeps the art found, under the typed name" do
      stub_search(status: 200, body: { data: [{ name: "Sisay, Weatherlight Captain", artist: "Anna Steinbauer",
                                                image_uris: { art_crop: "https://img/sisay.jpg" } }] })

      LookupArtJob.perform_now("Sisay")

      art = CommanderArt.find_by!(name_key: "sisay")
      assert_equal ["https://img/sisay.jpg"], art.art_urls
      assert_equal ["Sisay, Weatherlight Captain"], art.card_names
    end

    test "keeps a name not found, so it is not asked again every visit" do
      stub_search(status: 404, body: { object: "error" })

      LookupArtJob.perform_now("Blue Farm")

      assert_not CommanderArt.find_by!(name_key: "blue farm").found?
    end

    test "a slow or failing Scryfall is asked again 5 minutes later, and the art is kept then" do
      search = stub_request(:get, %r{api.scryfall.com/cards/search}).to_raise(Net::ReadTimeout).then
        .to_return(status: 503).then
        .to_return(status: 200, body: { data: [{ name: "Sisay, Weatherlight Captain", artist: "Anna Steinbauer",
                                                 image_uris: { art_crop: "https://img/sisay.jpg" } }] }.to_json)

      LookupArtJob.perform_now("Sisay")
      assert_enqueued_with(job: LookupArtJob, args: ["Sisay"])
      assert_in_delta 5.minutes.from_now.to_f, enqueued_jobs.last["scheduled_at"].to_time.to_f, 1.minute
      assert_nil CommanderArt.find_by(name_key: "sisay"), "a failure is not kept as a name not found"
      2.times { perform_enqueued_jobs }

      assert_requested search, times: 3
      assert_equal ["https://img/sisay.jpg"], CommanderArt.find_by!(name_key: "sisay").art_urls
    end

    test "the third failure in a row is raised, so Admin's errors show it" do
      stub_request(:get, %r{api.scryfall.com/cards/search}).to_raise(Net::ReadTimeout)

      LookupArtJob.perform_now("Sisay")
      perform_enqueued_jobs
      assert_raises(Net::ReadTimeout) { perform_enqueued_jobs }
      assert_no_enqueued_jobs(only: LookupArtJob)
      assert_requested :get, /api.scryfall.com/, times: 3
    end

    test "does nothing for a name already known" do
      CommanderArt.create!(name_key: "sisay", art_urls: ["https://img/sisay.jpg"], looked_up_at: Time.current,
                           colors: %w[W U B R G])

      LookupArtJob.perform_now("Sisay")

      assert_not_requested :get, /api.scryfall.com/
    end

    test "an art kept before colours existed gets its colours" do
      CommanderArt.create!(name_key: "sisay", art_urls: ["https://img/old.jpg"], looked_up_at: Time.current)
      stub_search(status: 200, body: { data: [{ name: "Sisay, Weatherlight Captain", artist: "Anna Steinbauer",
                                                color_identity: %w[B G R U W],
                                                image_uris: { art_crop: "https://img/sisay.jpg" } }] })

      LookupArtJob.perform_now("Sisay")

      assert_equal %w[W U B R G], CommanderArt.find_by!(name_key: "sisay").colors
    end

    test "an art whose second lookup finds nothing keeps its picture and is not asked again" do
      CommanderArt.create!(name_key: "sisay", art_urls: ["https://img/old.jpg"], looked_up_at: Time.current)
      stub_search(status: 404, body: { object: "error" })

      LookupArtJob.perform_now("Sisay")

      art = CommanderArt.find_by!(name_key: "sisay")
      assert_equal ["https://img/old.jpg"], art.art_urls
      assert_equal [], art.colors
    end
  end
end
