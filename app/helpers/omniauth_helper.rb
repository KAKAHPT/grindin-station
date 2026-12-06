# frozen_string_literal: true

# Which "Sign in with …" buttons to show: a provider is enabled when its client id is set.
module OmniauthHelper
  CLIENT_ID_ENV = { google_oauth2: "GOOGLE_CLIENT_ID", discord: "DISCORD_CLIENT_ID" }.freeze

  def oauth_enabled?(provider)
    ENV[CLIENT_ID_ENV.fetch(provider.to_sym)].present?
  end

  # A sentence that names the sign-in providers: its "…_google" wording while Discord sign-in is not set up, so
  # the site never mentions a button it does not have (owner, 2026-12-06). `key` is the full key with Discord.
  def oauth_t(key, **)
    return t(key, **) if oauth_enabled?(:discord)

    t(key.end_with?("_html") ? "#{key.delete_suffix('_html')}_google_html" : "#{key}_google", **)
  end
end
