# frozen_string_literal: true

# Permissions-Policy header (the standard name; Rails' permissions_policy DSL still writes the legacy
# Feature-Policy): the only device features the app uses are the full-screen round timer and,
# when somebody turns Near me on, where they are (near_me_controller.js).
Rails.application.config.action_dispatch.default_headers["Permissions-Policy"] =
  "camera=(), microphone=(), geolocation=(self), usb=(), payment=(), fullscreen=(self)"
