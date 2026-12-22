# frozen_string_literal: true

require "test_helper"

# The site moved to grindinstation.gg (owner, 2026-12-22); the old address only redirects. A text that names the
# site's address would go stale at the next move, so the texts say "the home page" instead.
class I18nSiteAddressTest < ActiveSupport::TestCase
  test "no text in the locale files names an old address of the site" do
    %w[en pt es].each do |locale|
      text = Rails.root.join("config/locales/#{locale}.yml").read
      assert_not text.include?("grindin.cedhpt.com"), "#{locale}.yml names grindin.cedhpt.com"
    end
  end
end
