# frozen_string_literal: true

module NoInternet
  # The Ruby the laptop runs, as one JSON text: offline/engine.rb and the site's own pairing files, unchanged.
  # offline/site_files.txt lists them, in the order they load. In production they are read once per process.
  module Bundle
    extend self

    def text = current.first

    # SHA-256 of the text: names this version of the rules in the action log ("engine").
    def digest = current.last

    # Its first letters, for a page or an address.
    def version = digest.first(12)

    private

    def current
      return read if Rails.configuration.enable_reloading

      @current ||= read
    end

    def read
      files = Rails.root.join("offline/site_files.txt").readlines(chomp: true)
      text = JSON.generate(engine: source("offline/engine.rb"),
                           files: files.index_with { |file| source("app/#{file}.rb") })
      [text, Digest::SHA256.hexdigest(text)]
    end

    # UTF-8 whatever the machine's locale says.
    def source(path) = Rails.root.join(path).read(encoding: "UTF-8")
  end
end
