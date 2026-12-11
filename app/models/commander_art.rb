# frozen_string_literal: true

# The card art of a commander name as players type it ("Kinnan", "Kraum / Tymna"), looked up on Scryfall once
# and kept. A name not found is tried again after RETRY_AFTER (a new card may have been printed).
class CommanderArt < ApplicationRecord
  RETRY_AFTER = 30.days

  def self.key_for(name) = name.to_s.squish.downcase

  # { name => CommanderArt with art, or nil }. Names never looked up (or not found long ago) are queued for a
  # lookup first, once per 10 minutes, so a later visit shows their art.
  def self.for(names)
    names = names.compact.uniq
    queue_lookups(names)
    found = where(name_key: names.map { |name| key_for(name) }).index_by(&:name_key)
    names.index_with { |name| found[key_for(name)]&.then { |art| art if art.found? } }
  end

  def self.queue_lookups(names)
    known = where(name_key: names.map { |name| key_for(name) }).index_by(&:name_key)
    names.each do |name|
      art = known[key_for(name)]
      next if art && !art.retry?
      next unless Rails.cache.write("commander_art:#{key_for(name)}", true, expires_in: 10.minutes, unless_exist: true)

      Commanders::LookupArtJob.perform_later(name)
    end
  end

  def found? = art_urls.any?

  # Not found long ago, or found before the colours were kept (colors nil; the site's Metagame page shows them).
  def retry? = found? ? colors.nil? : looked_up_at < RETRY_AFTER.ago

  # "Kinnan, Bonder Prodigy · Art: Jason Rainville" (Scryfall asks to credit the artist of an art crop).
  def credit
    card_names.zip(artists).map { |card, artist| "#{card} · #{I18n.t('profiles.art_by', artist: artist)}" }.join(" / ")
  end
end
