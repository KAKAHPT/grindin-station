# frozen_string_literal: true

# One card that can be a commander, by its real name (the front face of a two-faced card). The list comes from
# Scryfall (Commanders::SyncCardsJob, daily); players pick their commander from it, never free text.
class CommanderCard < ApplicationRecord
  SUGGESTIONS = 8

  before_validation { self.name_key = self.class.key_for(name) }

  # Capitals, accents and extra spaces do not matter when looking a name up.
  def self.key_for(name) = I18n.transliterate(name.to_s.squish).downcase

  # The card's real name for a name as typed or picked, nil when it is not in the list.
  def self.canonical(name) = find_by(name_key: key_for(name))&.name

  # The same for several names in one query, in the order given.
  def self.canonicals(names)
    keys = names.map { |name| key_for(name) }
    found = where(name_key: keys).pluck(:name_key, :name).to_h
    keys.map { |key| found[key] }
  end

  # Names for what the player has typed so far: those starting with it first, then those containing it.
  def self.suggest(typed)
    key = sanitize_sql_like(key_for(typed))
    return [] if key.length < 2

    starts = like("#{key}%").limit(SUGGESTIONS).pluck(:name)
    return starts if starts.size == SUGGESTIONS

    starts + like("%#{key}%").where.not(name: starts).limit(SUGGESTIONS - starts.size).pluck(:name)
  end

  def self.like(pattern) = where("name_key LIKE ?", pattern).order(:name_key)
end
