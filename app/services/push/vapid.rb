# frozen_string_literal: true

module Push
  # Who sends the notices (RFC 8292): a signed line the push services check, made with VAPID_PRIVATE_KEY (32 random
  # bytes, base64). The key must never change: every device turned on stops getting notices until it is turned on again.
  module Vapid
    # Apple asks for the same line to be used for a while; the services refuse one valid for more than a day.
    KEPT = 6.hours
    VALID = 12.hours

    extend self

    def key?
      bytes = secret
      bytes.bytesize == 32 && bytes.count("\0") < 32
    end

    # The browser's applicationServerKey.
    def public_key = Push.encode(point.to_octet_string(:uncompressed))

    # The Authorization header for one push service ("https://fcm.googleapis.com").
    def authorization(origin)
      Rails.cache.fetch(["push/vapid", public_key, origin], expires_in: KEPT) do
        "vapid t=#{token(origin)}, k=#{public_key}"
      end
    end

    private

    def secret = Push.decode(ENV["VAPID_PRIVATE_KEY"].to_s.strip)

    def group = OpenSSL::PKey::EC::Group.new(Encryption::CURVE)

    def point = group.generator.mul(OpenSSL::BN.new(secret, 2))

    def token(origin)
      claims = { aud: origin, exp: VALID.from_now.to_i, sub: "https://#{ENV.fetch('GS_DOMAIN', 'grindinstation.gg')}" }
      unsigned = [{ typ: "JWT", alg: "ES256" }, claims].map { |part| Push.encode(part.to_json) }.join(".")
      "#{unsigned}.#{Push.encode(signature(unsigned))}"
    end

    # OpenSSL signs as a pair of whole numbers; a JWT wants them as 32 bytes each.
    def signature(text)
      pair = OpenSSL::ASN1.decode(private_key.sign("SHA256", text)).value
      pair.map { |part| part.value.to_s(2).rjust(32, "\0") }.join
    end

    def private_key
      asn1 = OpenSSL::ASN1
      parts = [asn1::Integer(1), asn1::OctetString(secret), asn1::ObjectId(Encryption::CURVE, 0, :EXPLICIT),
               asn1::BitString(point.to_octet_string(:uncompressed), 1, :EXPLICIT)]
      OpenSSL::PKey.read(asn1::Sequence(parts).to_der)
    end
  end
end
