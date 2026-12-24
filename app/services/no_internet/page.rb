# frozen_string_literal: true

module NoInternet
  # What the emergency page is made of: the files a computer keeps to open it without internet, its texts in the
  # reader's language, and the version that names both. The page reads it as JSON (main.js, ready.js).
  class Page
    STYLES = %w[tailwind.css fonts.css no_internet.css].freeze
    PICTURES = %w[icons.svg mark.svg mosaic.jpg].freeze
    WASM = "no_internet/ruby.wasm"
    # Whatever else is written into the page itself.
    SOURCES = %w[app/views/layouts/no_internet.html.erb app/views/no_internet/pages/show.html.erb
                 app/views/shared/_mark.html.erb].freeze

    def initialize(helpers)
      @helpers = helpers
    end

    def to_h
      { version: version, locale: I18n.locale, icons: path("icons.svg"), wasm: path(WASM), files: files,
        bundle: "/no-internet/bundle", engine: Bundle.digest, staging: Staging.on?, texts: texts }
    end

    # A computer keeps one version at a time, whole; another one of anything here is another version.
    def version
      sources = SOURCES.map { |file| Rails.root.join(file).read }
      Digest::SHA256.hexdigest([files, Bundle.digest, I18n.locale, texts, sources, Staging.on?].to_json).first(16)
    end

    private

    def files = @files ||= [*STYLES, *PICTURES, *fonts, WASM].map { |name| path(name) } + scripts

    def fonts = Rails.root.glob("app/assets/fonts/*.woff2").map { |file| file.basename.to_s }.sort

    def scripts = JSON.parse(NoInternet.importmap.to_json(resolver: @helpers))["imports"].values

    def path(name) = @helpers.asset_path(name)

    # rounds: the few words the round page already has.
    def texts
      @texts ||= { page: I18n.t("no_internet.page"), update: I18n.t("no_internet.update", default: {}),
                   errors: I18n.t("no_internet.errors") }
    end
  end
end
