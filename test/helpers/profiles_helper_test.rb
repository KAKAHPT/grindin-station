# frozen_string_literal: true

require "test_helper"

class ProfilesHelperTest < ActionView::TestCase
  test "a country's flag is built from its two letters" do
    assert_equal "🇵🇹", country_flag("PT")
    assert_equal "🇳🇴", country_flag("no")
  end

  test "the country list puts Portugal and Spain first, then every country by name in the page's language" do
    I18n.with_locale(:pt) do
      options = country_options
      assert_equal [["🇵🇹 Portugal", "PT"], ["🇪🇸 Espanha", "ES"]], options.first(2)
      assert_equal 249, options.size
      assert_includes options, ["🇳🇴 Noruega", "NO"]

      rest = options.drop(2).map(&:first).map { |label| I18n.transliterate(label.split(" ", 2).last) }
      assert_equal rest.sort, rest
      assert_operator options.index(["🇿🇦 África do Sul", "ZA"]), :<, options.index(["🇩🇪 Alemanha", "DE"])
    end
  end

  test "a place reads whole, gold only for the first, a dash without one" do
    row = Struct.new(:position, :participants)
    assert_dom_equal '<b class="pp-win">1st</b> of 30', profile_position(row.new(1, 30))
    assert_dom_equal "<b>3rd</b> of 61", profile_position(row.new(3, 61))
    assert_equal "–", profile_position(row.new(nil, 61))
  end

  test "a code missing from the list stays offered, so saving the form keeps it" do
    assert_includes country_options("XK"), ["🇽🇰 XK", "XK"]
    assert_equal 250, country_options("XK").size
    assert_equal 249, country_options("PT").size
  end
end
