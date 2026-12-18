# frozen_string_literal: true

# Content security policy, in report-only mode: browsers log violations to the console but block nothing.
# To enforce it, set content_security_policy_report_only to false once a few event days show no violations.
# See https://guides.rubyonrails.org/security.html#content-security-policy-header

Rails.application.configure do
  config.content_security_policy do |policy|
    policy.default_src :self
    policy.script_src :self
    # Tailwind and Turbo set inline styles. The fonts are the site's own (layouts/_fonts, 2026-12-17).
    policy.style_src :self, :unsafe_inline
    policy.img_src :self, :data, :blob, :https
    policy.font_src :self, :data
    # 'self' covers the Action Cable websocket on the same host.
    policy.connect_src :self
    policy.object_src :none
    policy.frame_ancestors :none
    # Violations are logged by CspReportsController.
    policy.report_uri "/csp-reports"
  end

  # A fresh nonce per response for the importmap and module scripts; Turbo ignores the nonce when it
  # compares tracked head elements. Not style-src: a nonce there would switch off unsafe-inline.
  config.content_security_policy_nonce_generator = ->(_request) { SecureRandom.base64(16) }
  config.content_security_policy_nonce_directives = %w[script-src]

  # Enforced in test and production. Development stays report-only: web-console injects inline scripts.
  config.content_security_policy_report_only = Rails.env.development?
end
