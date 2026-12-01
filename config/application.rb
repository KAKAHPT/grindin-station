# frozen_string_literal: true

require_relative "boot"
require "rails/all"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module GrindinStation
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.0

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets tasks staging staging.rb])
    config.generators { |g| g.orm :active_record, primary_key_type: :uuid }

    config.i18n.default_locale = :en
    config.i18n.available_locales = %i[en pt es]

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # Phase 1 is cEDH PT only: times are entered and shown in Portuguese time.
    config.time_zone = "Lisbon"
    # config.eager_load_paths << Rails.root.join("extras")
  end
end
