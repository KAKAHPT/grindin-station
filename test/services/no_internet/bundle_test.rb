# frozen_string_literal: true

require "test_helper"

module NoInternet
  class BundleTest < ActiveSupport::TestCase
    test "the engine and the site's files as they are, in the order they load" do
      bundle = JSON.parse(Bundle.text)

      assert_equal Rails.root.join("offline/engine.rb").read, bundle["engine"]
      assert_equal Rails.root.join("offline/site_files.txt").read.split, bundle["files"].keys
      bundle["files"].each { |file, text| assert_equal Rails.root.join("app/#{file}.rb").read, text }
    end

    test "its digest names it" do
      assert_equal Digest::SHA256.hexdigest(Bundle.text), Bundle.digest
      assert_equal Bundle.digest.first(12), Bundle.version
    end

    test "read once, except where the code is reloaded" do
      assert_same Bundle.text, Bundle.text
      Rails.configuration.enable_reloading = true
      assert_not_same Bundle.text, Bundle.text
    ensure
      Rails.configuration.enable_reloading = false
    end

    # The image leaves out what .dockerignore names.
    test "its files go with the site to the server" do
      ignored = Rails.root.join(".dockerignore").readlines(chomp: true)
      assert_empty ignored.grep(%r{\A/?(offline|app)/?\z})
    end
  end
end
