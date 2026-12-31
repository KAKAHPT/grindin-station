# frozen_string_literal: true

require "test_helper"

# Each feat of a player and each line of a judge's record starts with its own symbol (ProfileFeatSymbolsHelper).
class ProfileFeatSymbolsTest < ActionView::TestCase
  include ProfileFeatSymbolsHelper

  test "every feat and every line of a judge's record has its symbol" do
    keys = Profiles::Feats::ORDER + %i[verified since] + I18n.t("profiles.judge.facts").keys

    assert_empty keys - PROFILE_FEAT_SYMBOLS.keys
    assert_empty PROFILE_FEAT_SYMBOLS.keys - keys, "a symbol nothing uses"
    keys.each { |key| assert_includes profile_feat_symbol(key), 'aria-hidden="true"' }
  end
end
