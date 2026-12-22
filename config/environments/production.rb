# frozen_string_literal: true

require "active_support/core_ext/integer/time"

Rails.application.configure do # rubocop:disable Metrics/BlockLength -- one environment, one block
  # Settings specified here will take precedence over those in config/application.rb.

  # Code is not reloaded between requests.
  config.enable_reloading = false

  # Eager load code on boot for better performance and memory savings (ignored by Rake tasks).
  config.eager_load = true

  # Full error reports are disabled.
  config.consider_all_requests_local = false

  # Turn on fragment caching in view templates.
  config.action_controller.perform_caching = true

  # Cache assets for far-future expiry since they are all digest stamped.
  config.public_file_server.headers = { "cache-control" => "public, max-age=#{1.year.to_i}" }

  # Enable serving of images, stylesheets, and JavaScripts from an asset server.
  # config.asset_host = "http://assets.example.com"

  # Store uploaded files on the local file system (see config/storage.yml for options).
  # The Kamal volume grindin_storage is mounted at /rails/storage.
  config.active_storage.service = :production_local

  # Assume all access to the app is happening through a SSL-terminating reverse proxy.
  config.assume_ssl = true

  # Force all access to the app over SSL, use Strict-Transport-Security, and use secure cookies.
  config.force_ssl = true

  # Skip http-to-https redirect for the default health check endpoint.
  # config.ssl_options = { redirect: { exclude: ->(request) { request.path == "/up" } } }

  # Log to STDOUT with the current request id as a default log tag.
  config.log_tags = [:request_id]
  config.logger   = ActiveSupport::TaggedLogging.logger($stdout)

  # Change to "debug" to log everything (including potentially personally-identifiable information!)
  config.log_level = ENV.fetch("RAILS_LOG_LEVEL", "info")

  # Prevent health checks from clogging up the logs.
  config.silence_healthcheck_path = "/up"

  # Don't log any deprecations.
  config.active_support.report_deprecations = false

  # Replace the default in-process memory cache store with a durable alternative.
  config.cache_store = :solid_cache_store

  # Replace the default in-process and non-durable queuing backend for Active Job.
  config.active_job.queue_adapter = :solid_queue
  config.solid_queue.connects_to = { database: { writing: :queue } }

  # Ignore bad email addresses and do not raise email delivery errors.
  # Set this to true and configure the email server for immediate delivery to raise delivery errors.
  # config.action_mailer.raise_delivery_errors = false

  # Set host to be used by links generated in mailer templates.
  config.action_mailer.default_url_options = { host: ENV.fetch("GS_DOMAIN", "example.com"), protocol: "https" }

  # Outgoing SMTP only when SMTP_ADDRESS is set (values come from Kamal secrets, never from the repository).
  if ENV["SMTP_ADDRESS"].present?
    config.action_mailer.delivery_method = :smtp
    config.action_mailer.smtp_settings = {
      address: ENV["SMTP_ADDRESS"],
      port: (ENV["SMTP_PORT"].presence || 587).to_i,
      domain: ENV["SMTP_DOMAIN"].presence || ENV["GS_DOMAIN"].presence,
      user_name: ENV["SMTP_USER_NAME"].presence,
      password: ENV["SMTP_PASSWORD"].presence,
      authentication: :plain,
      enable_starttls: true,
      # The 5 s default is too short for the provider's final "accepted" reply: the message went out but the job
      # was recorded as failed (Net::ReadTimeout).
      open_timeout: 10,
      read_timeout: 30
    }.compact
  else
    # No mail server configured: drop outgoing mail instead of failing jobs against localhost:25.
    config.action_mailer.perform_deliveries = false
    config.action_mailer.raise_delivery_errors = false
  end

  # Enable locale fallbacks for I18n (makes lookups for any locale fall back to
  # the I18n.default_locale when a translation cannot be found).
  config.i18n.fallbacks = true

  # Do not dump schema after migrations.
  config.active_record.dump_schema_after_migration = false

  # Only use :id for inspections in production.
  config.active_record.attributes_for_inspect = [:id]

  # Enable DNS rebinding protection and other `Host` header attacks.
  config.hosts << ENV["GS_DOMAIN"] if ENV["GS_DOMAIN"].present?
  # More addresses of the same site (owner, 2026-12-22: grindinstation.gg), comma separated.
  config.hosts.concat(ENV.fetch("GS_EXTRA_DOMAINS", "").split(",").map(&:strip).reject(&:empty?))
  # A page opened on an old address moves to the same page on GS_DOMAIN (lib/old_host_redirect.rb).
  require "old_host_redirect"
  config.middleware.insert_before ActionDispatch::HostAuthorization, OldHostRedirect,
                                  from: ENV.fetch("GS_REDIRECT_FROM", ""), to: ENV.fetch("GS_DOMAIN", "")
  # Skip host checks for the kamal-proxy health check (it calls the container by IP).
  config.host_authorization = { exclude: ->(request) { request.path == "/up" } }
  # config.hosts = [
  #   "example.com",     # Allow requests from example.com
  #   /.*\.example\.com/ # Allow requests from subdomains like `www.example.com`
  # ]
  #
  # Skip DNS rebinding protection for the default health check endpoint.
  # config.host_authorization = { exclude: ->(request) { request.path == "/up" } }
end
