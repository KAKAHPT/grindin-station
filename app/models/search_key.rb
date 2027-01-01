# frozen_string_literal: true

# How a list's search compares a text: without capitals or accents ("Rúben", "Ødegård"). A letter with no Latin twin
# (Cyrillic, Japanese) stays as it is, where transliterate alone makes every one of them the same "?".
module SearchKey
  # Phones write a curly apostrophe in "Ludevic's".
  CURLY = "‘’"

  def self.of(text)
    plain = text.to_s.tr(CURLY, "'").unicode_normalize(:nfd).gsub(/\p{Mn}/, "")
    plain.gsub(/[^[:ascii:]]/) { |letter| I18n.transliterate(letter, replacement: letter) }.downcase.squish
  end
end
