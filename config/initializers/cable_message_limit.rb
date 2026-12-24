# frozen_string_literal: true

require "websocket/driver"

# Limits on what a browser may send through the live connection; Action Cable (8.1) has none. The site's pages only send
# short subscribe commands, a few per page: a longer message closes the connection, and subscriptions past the limit
# are ignored. What the server sends is not limited. test/channels/message_limit_test.rb fails if an update of either
# gem goes round this.
module CableMessageLimit
  MAX_BYTES = 64 * 1024
  MAX_SUBSCRIPTIONS = 100

  module Messages
    def rack(socket, options = {}) = super(socket, { max_length: MAX_BYTES }.merge(options))
  end

  module Subscriptions
    def add(data)
      super if identifiers.size < MAX_SUBSCRIPTIONS
    end
  end
end

WebSocket::Driver.singleton_class.prepend(CableMessageLimit::Messages)
ActiveSupport.on_load(:action_cable_connection) do
  ActionCable::Connection::Subscriptions.prepend(CableMessageLimit::Subscriptions)
end
