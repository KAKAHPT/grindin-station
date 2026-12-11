# frozen_string_literal: true

# The share dialog's QR code (owner, 2026-12-11): a picture of the full link of a page of this site, for a phone's
# camera. Only a path on this site (it starts with one slash, no spaces, no other host), so the server never draws
# a code that leads elsewhere.
class ShareQrController < ApplicationController
  allow_unauthenticated_access
  rate_limit to: 120, within: 1.minute, by: -> { request.remote_ip }

  PATH = %r{\A/(?![/\\])[^\s\\]{0,299}\z}

  def show
    path = params[:path].to_s
    return head(:not_found) unless PATH.match?(path)

    expires_in 1.day, public: true
    svg = RQRCode::QRCode.new(request.base_url + path).as_svg(module_size: 6, standalone: true, use_path: true,
                                                              color: "000", fill: "fff")
    send_data svg, type: "image/svg+xml", disposition: "inline"
  end
end
