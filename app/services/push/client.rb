# frozen_string_literal: true

require "net/http"

module Push
  # Hands one sealed message to a device's push service. Only to the services Push.endpoint knows, asked again here.
  module Client
    TIMEOUT = 5

    extend self

    # topic: a later message with the same one takes the place of an undelivered earlier one.
    def deliver(device, text, ttl:, topic:)
      uri = Push.endpoint(device.endpoint) or raise Gone
      check(uri, post(uri, seal(device, text), ttl, topic).code.to_i)
    rescue *Discord::Client::NETWORK_ERRORS => e
      raise Unavailable, "#{uri.host} #{e.class.name}"
    end

    private

    def check(uri, status)
      case status
      when 200..299 then nil
      when 404, 410 then raise Gone
      when 429, 500.. then raise Unavailable, "#{uri.host} #{status}"
      else raise Refused, "#{uri.host} #{status}"
      end
    end

    def seal(device, text)
      Encryption.call(text, p256dh: Push.decode(device.p256dh), auth: Push.decode(device.auth))
    end

    def post(uri, body, ttl, topic)
      request = Net::HTTP::Post.new(uri.request_uri)
      { "Content-Type" => "application/octet-stream", "Content-Encoding" => "aes128gcm", "TTL" => ttl.to_s,
        "Urgency" => "high", "Topic" => topic, "Authorization" => Vapid.authorization("https://#{uri.host}") }
        .each { |name, value| request[name] = value }
      request.body = body
      connection(uri).start { |http| http.request(request) }
    end

    def connection(uri)
      Net::HTTP.new(uri.host, 443).tap do |http|
        http.use_ssl = true
        http.open_timeout = TIMEOUT
        http.read_timeout = TIMEOUT
        http.max_retries = 0
      end
    end
  end
end
