# frozen_string_literal: true

# Grindin Station Stream Kit (module `stream_kit`, 2026-12-24): an organizer signs in inside OBS, opens an event and
# runs the stream from one dock. An admin gives the kit; its tables are `stream_kit_*`.
#
#   dock (StreamKit::DockController)  --commands-->  Kit#state  --"version n"-->  overlay (StreamKit::LiveController)
#
# The dock has its own small session (StreamKit::Dock): it controls the stream, never tournaments or the account. The
# overlay page in OBS only reads, with a token that is good for nothing else.
module StreamKit
  # Signed values a page carries: the overlay's link in OBS and the pass to listen for changes.
  OVERLAY = :stream_kit_overlay
  CHANNEL = :stream_kit_channel
  LANGUAGES = %w[en pt es].freeze

  def self.table_name_prefix = "stream_kit_"

  def self.digest(value) = OpenSSL::Digest::SHA256.hexdigest(value.to_s)

  def self.ms(time) = time && (time.to_f * 1000).round

  # Something of this event changed (a table, a round, the seats): whoever streams it asks for the news. Called by the
  # live jobs and by the changes people make; without the module, or with nobody streaming it, it costs one small query
  # at most.
  def self.event_changed(event_id)
    return unless Features.on?(:stream_kit)

    Kit.where(event_id: event_id).find_each(&:announce)
  end
end
