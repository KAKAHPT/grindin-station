# frozen_string_literal: true

module Push
  # A push message sealed for one device (RFC 8291, aes128gcm of RFC 8188): only its browser can open it, never the
  # push service. By hand on Ruby's own OpenSSL, checked against the RFC's example: the gem that does it brings a
  # second OpenSSL for the whole app.
  module Encryption
    CURVE = "prime256v1"
    RECORD = 4096

    extend self

    # A browser's public key: 65 bytes, a real point of the curve.
    def receiver?(bytes)
      bytes.bytesize == 65 && bytes.getbyte(0) == 4 && point(bytes).on_curve?
    rescue OpenSSL::PKey::EC::Point::Error
      false
    end

    # p256dh and auth: the browser's key and secret, as raw bytes. salt and server are fresh for each message.
    def call(text, p256dh:, auth:, salt: OpenSSL::Random.random_bytes(16), server: OpenSSL::PKey::EC.generate(CURVE))
      mine = server.public_key.to_octet_string(:uncompressed)
      shared = derive(server.dh_compute_key(point(p256dh)), auth, "WebPush: info\0".b + p256dh + mine, 32)
      sealed = seal(text, key: derive(shared, salt, "Content-Encoding: aes128gcm\0", 16),
                          nonce: derive(shared, salt, "Content-Encoding: nonce\0", 12))
      salt + [RECORD, mine.bytesize].pack("NC") + mine + sealed
    end

    private

    def point(bytes) = OpenSSL::PKey::EC::Point.new(OpenSSL::PKey::EC::Group.new(CURVE), OpenSSL::BN.new(bytes, 2))

    def derive(secret, salt, info, length)
      OpenSSL::KDF.hkdf(secret, salt: salt, info: info, length: length, hash: "SHA256")
    end

    # \x02 ends the last (and only) record.
    def seal(text, key:, nonce:)
      cipher = OpenSSL::Cipher.new("aes-128-gcm").encrypt
      cipher.key = key
      cipher.iv = nonce
      cipher.update(text.b + "\x02".b) + cipher.final + cipher.auth_tag
    end
  end
end
