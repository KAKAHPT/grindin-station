# frozen_string_literal: true

require "test_helper"

module Organizer
  # Writing to players from Community: the window with who gets it, then the sending.
  class CommunityMessagesControllerTest < ActionDispatch::IntegrationTest
    include CommunityWorld
    include Collaborators

    FRAME = { "Turbo-Frame" => "modal" }.freeze

    setup do
      @organizer = other_organizer
      @me = @organizer.user
      @rita, @marek = %w[Rita Marek].map { |name| community_player(name) }
      played([@rita, @marek], on: 3.days.ago.to_date.iso8601)
      post session_path, params: { session: { email_address: @me.email_address, password: "password123" } }
    end

    def ask(*players, **params)
      post window_organizer_community_messages_path, params: { players: ids(players), **params }, headers: FRAME
    end

    def write(*players, body: "5 euros off the next entry", **params)
      post organizer_community_messages_path, params: { players: ids(players), body: body, **params },
                                              as: :turbo_stream, headers: FRAME
    end

    def ids(players) = players.map { |player| player.try(:id) || player }.join(" ")

    test "the window names one player, or says how many" do
      ask(@rita)
      assert_select "turbo-frame#modal h3", text: "Message Rita"
      ask(@rita, @marek, chosen: "1")
      assert_select "h3", text: "Message 2 players"
      assert_select "form[data-community-send][data-chosen]" do
        assert_select "textarea[name=body][maxlength='300'][required]", 1
        assert_select "input[name=players][value=?]", ids([@rita, @marek])
      end
      assert_select "button, input[type=submit]", text: "Send message"
    end

    test "the window says how many do not get it; with nobody left there is nothing to write" do
      @rita.user.update!(organizer_messages: false)
      ask(@rita, @marek)
      assert_select "[data-community-left-out]", text: "1 player takes no messages."
      assert_select "textarea", 1

      ask(@rita)
      assert_select "textarea", 0
      assert_select "form[data-community-send]", 0
    end

    test "sending puts it under each bell, closes the window and says how many" do
      assert_difference -> { Notification.where(kind: "community_message").count }, 2 do
        write(@rita, @marek)
      end
      assert_response :success
      assert_select "turbo-stream[action=update][target=modal]", 1
      assert_equal "Message sent to 2 players.", flash[:notice]
    end

    test "a second click tells nobody twice and says so" do
      write(@rita)
      assert_no_difference(-> { Notification.where(kind: "community_message").count }) { write(@rita) }
      assert_response :unprocessable_content
      assert_select "turbo-frame#modal [role=alert]", text: "They already have this message."
    end

    test "a refusal speaks of one player or of several" do
      { "pt" => ["Já recebeu esta mensagem.", "Já receberam esta mensagem."],
        "es" => ["Ya tiene este mensaje.", "Ya tienen este mensaje."] }.each do |locale, texts|
        write(@rita, @marek, body: "In #{locale}")
        [[@rita], [@rita, @marek]].zip(texts) do |players, text|
          write(*players, body: "In #{locale}", locale: locale)
          assert_select "[role=alert]", text: text
        end
      end

      write(@rita, body: "A third", locale: "pt")
      assert_select "[role=alert]", text: "Não pode receber agora uma mensagem tua."
    end

    test "a refusal keeps what was written and who was chosen" do
      Community::SendMessage::SENDS_A_DAY.times { |i| @organizer.community_messages.create!(body: "m#{i}") }
      write(@rita, @marek, body: "Keep these words", chosen: "1")
      assert_response :unprocessable_content
      assert_select "[role=alert]", text: "You have sent 20 messages in 24 hours. Try again later."
      assert_select "textarea", text: "Keep these words"
      assert_select "form[data-chosen] input[name=players][value=?]", ids([@rita, @marek])
    end

    test "no words, or too many, are refused" do
      ["", "  ", "a" * 301].each do |body|
        write(@rita, body: body)
        assert_response :unprocessable_content
        assert_select "[role=alert]", text: "Write a message of up to 300 characters."
      end
      assert_equal 0, CommunityMessage.count
    end

    test "a stranger gets nothing, whatever ids are sent" do
      write(community_player("Stranger"))
      assert_response :unprocessable_content
      assert_equal 0, CommunityMessage.count
    end

    test "a suspended organizer sends nothing" do
      @organizer.update!(suspended_at: Time.current)
      write(@rita)
      assert_response :redirect
      assert_equal 0, CommunityMessage.count
    end
  end
end
