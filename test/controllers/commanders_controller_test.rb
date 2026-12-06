# frozen_string_literal: true

require "test_helper"

class CommandersControllerTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  test "anyone gets the names for what was typed, as JSON" do
    ["Tymna the Weaver", "Kraum, Ludevic's Opus"].each { |name| CommanderCard.create!(name: name) }

    assert_no_enqueued_jobs do
      get commanders_path, params: { q: "tym" }
    end

    assert_response :success
    assert_equal ["Tymna the Weaver"], response.parsed_body
    assert_equal([], get(commanders_path, params: { q: "t" }).then { response.parsed_body })
  end

  test "an empty list asks for the first sync" do
    assert_enqueued_jobs 1, only: Commanders::SyncCardsJob do
      get commanders_path, params: { q: "tym" }
    end
    assert_equal [], response.parsed_body
  end
end
