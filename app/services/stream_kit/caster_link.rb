# frozen_string_literal: true

module StreamKit
  # A caster at home sends camera and voice through VDO.Ninja (peer to peer, no account). The room's name and password
  # come from the kit's key and the open event, so nothing is stored, a link is good for one event only and "New link
  # for OBS" ends them too. OBS never holds the
  # address: its sources open StreamKit::LiveController#caster, which asks for the one in use now.
  class CasterLink
    HOST = "https://vdo.ninja"

    def initialize(kit, number)
      @kit = kit
      @number = number
    end

    # For the caster, on their own computer.
    def send_url = url(push: room, password: password, webcam: nil, quality: 1, label: "Caster#{@number}")

    # For OBS.
    def view_url = url(view: room, password: password, cleanoutput: nil, transparent: nil, autoplay: nil)

    private

    def room = "gs#{secret('room').first(20)}"
    def password = secret("password").first(20)

    def secret(part)
      key = Rails.application.key_generator.generate_key("stream kit caster", 32)
      OpenSSL::HMAC.hexdigest("SHA256", key, [@kit.id, @kit.overlay_key, @kit.event_id, @number, part].join(":"))
    end

    # A parameter with no value is written alone, as VDO.Ninja reads it.
    def url(**params)
      "#{HOST}/?#{params.map { |name, value| [name, value].compact.join('=') }.join('&')}"
    end
  end
end
