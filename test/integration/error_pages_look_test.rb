# frozen_string_literal: true

require "test_helper"

# The static error pages (public/*.html) wear the site's own look (owner, 2026-12-09: the 404 still had the old
# turquoise and near-black colours): the page ground, the sign-in card's dark glass, a white button, the G tile without
# the icon's black square, no accent colour.
class ErrorPagesLookTest < ActiveSupport::TestCase
  PAGES = %w[400 404 406-unsupported-browser 422 500].freeze
  OLD_COLOURS = %w[#2dd4bf #6ff2e0 #111315 #1b1e22 #261B23].freeze

  PAGES.each do |page|
    test "#{page} uses the site's look" do
      html = Rails.public_path.join("#{page}.html").read
      OLD_COLOURS.each { |colour| assert_not_includes html.downcase, colour.downcase, "#{page}: old colour #{colour}" }
      assert_includes html, "background: #181b1f"
      assert_includes html, "background: rgb(30 34 39 / 0.82)"
      assert_includes html, "<svg"
      assert_includes html, 'href="/"'
    end
  end
end
