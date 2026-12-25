# frozen_string_literal: true

require "test_helper"

# The owner's rules of 2026-12-25 (CLAUDE.md, "The no-slop rules"), read from the files themselves.
class DesignRulesTest < ActiveSupport::TestCase
  SIZES = %w[12 13 14 16 20 24 32].freeze
  LARGEST_LISTED = 32
  # The life counter, the TV screens, printed sheets, e-mails and the stream have their own letters.
  APART = %r{/(layouts|timers|print|discord|stream|stream_kit|no_internet|pwa)/|mailer|_print}
  VIEWS = Rails.root.glob("app/{views,helpers}/**/*.{erb,rb}").reject { |file| file.to_s.match?(APART) }

  test "letters in the pages have one of the seven sizes, or are larger" do
    odd =
      VIEWS.flat_map do |file|
        file.read.scan(/text-\[([\d.]+)(px|rem)\]/).filter_map do |number, unit|
          size = unit == "rem" ? number.to_f * 16 : number.to_f
          "#{file.basename}: #{number}#{unit}" if size <= LARGEST_LISTED && SIZES.exclude?(size.to_i.to_s)
        end
      end
    assert_empty odd
  end

  test "no page writes its small labels in capitals" do
    shouting = VIEWS.select { |file| file.read.match?(/\buppercase\b/) }
    assert_empty shouting.map(&:to_s)
  end

  test "an on and off button is the switch, never a pressed button with the word" do
    assert_empty VIEWS.select { |file| file.read.match?(/co-check|metagame_exclude\b/) }.map(&:to_s)
  end

  test "no script opens the browser's own question" do
    scripts = Rails.root.glob("app/javascript/**/*.js")
    assert_empty(scripts.select { |file| file.read.include?("window.confirm(") }.map { |file| file.basename.to_s })
  end

  test "no arrows inside the texts" do
    texts = Rails.root.glob("config/locales/{en,pt,es}.yml")
    assert_empty(texts.select { |file| file.read.include?("→") }.map { |file| file.basename.to_s })
  end
end
