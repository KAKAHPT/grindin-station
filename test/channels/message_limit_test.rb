# frozen_string_literal: true

require "test_helper"

# What a browser may send through the live connection (config/initializers/cable_message_limit.rb), asked of the
# driver Action Cable itself builds, so an update of Rails that builds it another way fails here.
class MessageLimitTest < ActiveSupport::TestCase
  class Loop
    def post(...) = nil
    def attach(...) = nil
  end

  class Target
    attr_reader :closed, :messages

    def initialize = @messages = []
    def on_open = nil
    def on_message(data) = @messages << data
    def on_error(_message) = nil
    def on_close(_reason, code) = @closed = code
  end

  setup do
    env = Rack::MockRequest.env_for("/cable", "HTTP_CONNECTION" => "Upgrade", "HTTP_UPGRADE" => "websocket",
                                              "HTTP_SEC_WEBSOCKET_KEY" => "dGhlIHNhbXBsZSBub25jZQ==",
                                              "HTTP_SEC_WEBSOCKET_VERSION" => "13")
    @target = Target.new
    @socket = ActionCable::Connection::ClientSocket.new(env, @target, Loop.new, ActionCable::INTERNAL[:protocols])
    @socket.define_singleton_method(:write) { |_data| nil }
    @driver = @socket.instance_variable_get(:@driver)
    @driver.start
  end

  # A masked text frame, as a browser sends it; more: its message goes on in the next frame.
  def frame(text, more: false, opcode: 1)
    length = text.bytesize < 126 ? [text.bytesize | 0x80].pack("C") : [127 | 0x80, text.bytesize].pack("CQ>")
    [(more ? 0 : 0x80) | opcode].pack("C") + length + ("\0" * 4) + text
  end

  test "a page's subscribe commands go through" do
    command = { command: "subscribe", identifier: { channel: "Turbo::StreamsChannel", name: "x" * 4000 }.to_json }
    @socket.parse(frame(command.to_json))

    assert_equal [command.to_json], @target.messages
    assert_nil @target.closed
  end

  test "a message over the limit closes the connection, whole or in pieces" do
    @socket.parse(frame("x" * (CableMessageLimit::MAX_BYTES + 1)))
    assert_equal 1009, @target.closed
    assert_empty @target.messages
  end

  test "a connection keeps a hundred subscriptions at most, far more than a page has" do
    log = StringIO.new
    subscriptions = ActionCable::Connection::Subscriptions.new(Struct.new(:logger).new(Logger.new(log)))
    more = { "identifier" => { channel: "Object" }.to_json }
    fill = ->(count) { subscriptions.instance_variable_set(:@subscriptions, Array.new(count) { |i| [i, nil] }.to_h) }

    assert_equal ApplicationCable::Connection, ActionCable.server.config.connection_class.call
    fill.call(99)
    subscriptions.add(more)
    assert_match(/Subscription class not found/, log.string, "under the limit it reaches Action Cable")

    log.truncate(0)
    fill.call(100)
    subscriptions.add(more)
    assert_empty log.string
  end

  test "one message sent in many small pieces is limited too" do
    @socket.parse(frame("x" * 30_000, more: true))
    3.times { @socket.parse(frame("x" * 30_000, more: true, opcode: 0)) }

    assert_equal 1009, @target.closed
  end
end
