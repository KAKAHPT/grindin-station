# frozen_string_literal: true

require "test_helper"

# en, pt and es carry the same keys: the app's own files (config/locales/{en,pt,es}.yml) key for key with no empty
# copy, and the loaded translations (framework keys included: dates, numbers, errors) cover every en key.
class I18nParityTest < ActiveSupport::TestCase
  LOCALES = %i[en pt es].freeze
  PLURAL_KEYS = %i[zero one two few many other].freeze

  test "the available locales are en, pt and es" do
    assert_equal LOCALES, I18n.available_locales
  end

  # YAML reads a bare on/off/yes/no/true/false key as a boolean, and I18n never finds it: t("decks.off") said
  # "Translation missing" (found 2026-12-09). Quote such keys or pick another name.
  test "every key in the locale files is a string" do
    Rails.root.glob("config/locales/*.yml").each do |file|
      odd = non_string_keys(YAML.load_file(file))
      assert_empty odd, "#{File.basename(file)}: keys read as non-strings"
    end
  end

  # YAML keeps only the last of two keys with one name: the first one's texts are lost without a word (2026-12-25).
  test "no key is written twice in one place" do
    Rails.root.glob("config/locales/*.yml").each do |file|
      assert_empty doubled_keys(Psych.parse_file(file)), "#{File.basename(file)}: written twice"
    end
  end

  test "the app locale files have identical keys and no empty strings" do
    keys =
      LOCALES.index_with do |locale|
        leaves(YAML.load_file(Rails.root.join("config/locales/#{locale}.yml")).fetch(locale.to_s))
      end

    LOCALES.drop(1).each do |locale|
      assert_empty keys[:en].keys - keys[locale].keys, "keys missing in #{locale}"
      assert_empty keys[locale].keys - keys[:en].keys, "keys in #{locale} but not in en"
    end
    LOCALES.each do |locale|
      empty = keys[locale].select { |_, value| value.is_a?(String) && value.strip.empty? }.keys
      assert_empty empty, "empty strings in #{locale}"
    end
  end

  test "the loaded translations, framework keys included, match across locales" do
    I18n.backend.send(:init_translations)
    translations = I18n.backend.send(:translations)
    keys = LOCALES.index_with { |locale| translation_keys(translations.fetch(locale)) }

    LOCALES.drop(1).each { |locale| assert_empty keys[:en] - keys[locale], "keys missing in #{locale}" }
    # pt and es also translate dev-only framework messages (web-console, sessions) the test env does not load in en.
    assert_equal keys[:pt].sort, keys[:es].sort
  end

  test "es formats dates and pluralizes" do
    assert_equal "04 de noviembre de 2026", I18n.l(Date.new(2026, 11, 4), format: :long, locale: :es)
    assert_equal "3 rondas suizas", I18n.t("organizer.shell.swiss_rounds", count: 3, locale: :es)
    assert_equal "1 ronda suiza", I18n.t("organizer.shell.swiss_rounds", count: 1, locale: :es)
  end

  private

  def doubled_keys(node, path = nil) # rubocop:disable Metrics/AbcSize
    return node.children.to_a.flat_map { |child| doubled_keys(child, path) } unless node.is_a?(Psych::Nodes::Mapping)

    pairs = node.children.each_slice(2).map { |key, value| ["#{path}.#{key.value}", value] }
    pairs.map(&:first).tally.select { |_, times| times > 1 }.keys + pairs.flat_map do |key, value|
      doubled_keys(value, key)
    end
  end

  # Every leaf with its value; arrays (day names, landing steps) are leaves.
  def leaves(hash, prefix = nil)
    hash.each_with_object({}) do |(key, value), out|
      path = [prefix, key].compact.join(".")
      value.is_a?(Hash) ? out.merge!(leaves(value, path)) : out[path] = value
    end
  end

  # Paths of the keys YAML did not read as strings (booleans from bare on/off, numbers).
  def non_string_keys(node, path = [])
    return [] unless node.is_a?(Hash)

    node.flat_map do |key, value|
      here = path + [key]
      key.is_a?(String) ? non_string_keys(value, here) : [here.join(".")]
    end
  end

  # A hash made only of plural forms counts as one key: a language may use plural forms for a plain string.
  def translation_keys(hash, prefix = nil)
    hash.flat_map do |key, value|
      path = [prefix, key].compact.join(".")
      value.is_a?(Hash) && !(value.keys - PLURAL_KEYS).empty? ? translation_keys(value, path) : [path]
    end
  end
end
