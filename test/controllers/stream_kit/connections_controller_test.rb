# frozen_string_literal: true

require "test_helper"

module StreamKit
  # /stream, on the phone.
  class ConnectionsControllerTest < ActionDispatch::IntegrationTest
    include StreamKitTestHelper

    setup do
      @user = users(:organizer_user).tap { |user| user.update!(password: "password123") }
      @row, @code, @secret = Pairing.start!(device: "OBS · Windows")
    end

    def sign_in
      post(session_path, params: { session: { email_address: @user.email_address, password: "password123" } })
    end

    test "signing in first comes back to the code" do
      get stream_connect_path(code: @code)
      assert_redirected_to new_session_path
      sign_in

      assert_match(/code=#{@code}/, response.location)
    end

    test "opening the address answers nothing; the yes does" do
      sign_in
      get stream_connect_path(code: @code.downcase)
      assert_select "[data-stream-pairing]"
      assert_equal :waiting, Pairing.collect(@secret)

      post stream_connect_path, params: { code: @code, answer: "yes" }
      follow_redirect!
      assert_select "[data-stream-done=yes]"
      assert_equal @user, Pairing.collect(@secret)
    end

    test "no, an old code and an unknown one" do
      sign_in
      post stream_connect_path, params: { code: @code, answer: "no" }
      assert_equal :gone, Pairing.collect(@secret)

      _, old, = Pairing.start!
      travel(11.minutes) { get(stream_connect_path(code: old)) && assert_select("[data-stream-pairing]", false) }
      post stream_connect_path, params: { code: "BBBBBBBB", answer: "yes" }
      assert_redirected_to stream_connect_path
    end
  end
end
