# frozen_string_literal: true

require "test_helper"

module Organizer
  # Organizer mode without the lines that said the title or the field again (2026-12-24): the circuit's page and
  # form, the organizer page's editor, Add player, Invitations and the side pages. What explains a rule stays.
  class ShortTextsTest < ActionDispatch::IntegrationTest
    include StreamKitTestHelper

    setup do
      @organizer = event_organizers(:standard_organizer)
      post session_path, params: { session: { email_address: @organizer.user.email_address, password: "password123" } }
    end

    test "the circuit page has no line under Events, Points and Settings, nor 0 players over an empty table" do
      circuit = Circuit.create!(name: "Liga Norte", event_organizer: @organizer)
      get organizer_circuit_path(circuit)

      %w[events points standings settings].each { |id| assert_select "#circuit-#{id} h2 + p", 0 }
      assert_select "#circuit-standings [data-empty-note]", 1
      assert_select ".co-savebar p", 0
      assert_select "form.co-points[data-turbo-confirm]", 1
    end

    test "the circuit form explains only the final" do
      get new_organizer_circuit_path
      assert_select ".cf-choice small", 1
      assert_select ".form-help", text: "Blank: the cards show the year of the latest event."
    end

    test "the organizer page's editor names its fields once and keeps the list's tick before About you" do
      @organizer.update!(listed: false)
      get edit_organizer_about_path

      assert_equal ["About you", "Links"], css_select(".form-section").map(&:text)
      labels = css_select(".file-field").map { |file| file.parent.at("label").text }
      assert_equal %w[Logo Banner], labels
      page = response.body
      assert_operator page.index("event_organizer[banner]"), :<, page.index("event_organizer[listed]")
      assert_operator page.index("event_organizer[listed]"), :<, page.index("data-organizer-unlisted")
      assert_operator page.index("data-organizer-unlisted"), :<, page.index("About you")
    end

    test "in the forms a line of help says one thing: 16 words at most, in the three languages" do
      %w[en pt es].each do |locale|
        [edit_organizer_about_path(locale: locale), new_organizer_tournament_path(locale: locale),
         new_organizer_league_path(locale: locale), new_organizer_circuit_path(locale: locale),
         new_judge_request_path(locale: locale)].each do |path|
          get path
          assert_response :success
          texts = css_select(".form-help, .cf-choice small").map { |line| line.text.squish }
          assert_empty texts.select { |text| text.split.size > 16 }, path
        end
      end
    end

    test "Add player by name has no line of its own and Invitations asks for two letters" do
      tournament = TournamentBuilder.build(players: 4, organizer: @organizer)
      get new_organizer_tournament_event_participant_path(tournament)
      assert_select "[data-mode=name] .form-help:not([hidden])", 0
      assert_select "[data-mode=manual] .form-help", 1

      get organizer_tournament_invitations_path(tournament)
      assert_select "[data-invite-search] input[type=search][minlength='2']", 1
    end

    test "Settings, My Subscription and Organize together open with the title alone" do
      [organizer_settings_path, organizer_subscription_path, organizer_collaborations_path].each do |path|
        get path
        assert_response :success
        assert_select "h1 + p", 0, path
      end
    end

    test "the Stream Kit page says until when only when there is an end" do
      kit = stream_kit
      get organizer_stream_kit_path
      assert_select "h1 + p", 0

      kit.update!(ends_on: Date.new(2027, 1, 31))
      get organizer_stream_kit_path
      assert_select "h1 + p[data-kit-ends]", text: "Yours until 31 Jan 2027."
    end
  end
end
