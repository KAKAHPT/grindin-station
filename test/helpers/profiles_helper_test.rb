# frozen_string_literal: true

require "test_helper"

class ProfilesHelperTest < ActionView::TestCase
  include ProfileMarksHelper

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

  test "the cut tag never wraps, so a narrow phone row keeps TOP 4 on one line" do
    row = Struct.new(:made_cut, :cut_size).new(true, 4)
    tag = Nokogiri::HTML.fragment(profile_cut_tag(row)).at("span")
    assert_equal "Top 4", tag.text
    assert_includes tag["class"].split, "whitespace-nowrap"
    assert_includes tag["class"].split, "shrink-0"
  end

  test "before the event name: a trophy for a win, a medal for 2nd to 4th, a plain medal for a cut, else nothing" do
    row = Struct.new(:position, :made_cut)
    { [1, true] => %w[win Won], [3, true] => ["top4", "Top 4"], [9, true] => ["cut", "Top cut"],
      [nil, true] => ["cut", "Top cut"] }.each do |(position, cut), (kind, title)|
      mark = Nokogiri::HTML.fragment(profile_achievement_mark(row.new(position, cut))).at("[data-achievement-mark]")
      assert_equal kind, mark["data-achievement-mark"]
      assert_equal title, mark.at("title").text
      assert_equal PROFILE_ACHIEVEMENT_SHAPES.fetch(kind.to_sym).size, mark.element_children.size - 1
      assert_includes mark["class"].split, "pf-mark-#{kind}" # gold, silver or bronze
    end
    assert_nil profile_achievement_mark(row.new(12, false))
  end

  test "a code missing from the list stays offered, so saving the form keeps it" do
    assert_includes country_options("XK"), ["🇽🇰 XK", "XK"]
    assert_equal 250, country_options("XK").size
    assert_equal 249, country_options("PT").size
  end
end
