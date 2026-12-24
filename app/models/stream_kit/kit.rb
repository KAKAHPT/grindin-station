# frozen_string_literal: true

module StreamKit
  # The kit of one organizer: who may use it and until when, the event open in the dock and what is on stream. The
  # state is only written by StreamKit::Command, under the row's lock.
  class Kit < ApplicationRecord
    # OBS says it is there every PING seconds (stream/live.js); quiet for longer, the dock says it is closed.
    OBS_QUIET = 75.seconds
    # How long the open event keeps its last screens (champion, standings, end) when the access ran out during it.
    LAST_SCREENS = 12.hours

    belongs_to :event_organizer
    belongs_to :granted_by, class_name: "User", optional: true
    belongs_to :event, optional: true
    has_many :brands, class_name: "StreamKit::Brand", dependent: :destroy
    has_many :sponsors, -> { order(:position, :created_at) }, class_name: "StreamKit::Sponsor", dependent: :destroy,
                                                              inverse_of: :kit
    has_many :docks, class_name: "StreamKit::Dock", dependent: :nullify
    has_many :reports, class_name: "StreamKit::Report", dependent: :destroy

    generates_token_for(StreamKit::OVERLAY) { overlay_key }
    before_validation(on: :create) { self.overlay_key ||= SecureRandom.hex(16) }

    scope :active, -> { where(revoked_at: nil).where("ends_on IS NULL OR ends_on >= ?", Time.zone.today) }

    def self.for_overlay(token) = find_by_token_for(StreamKit::OVERLAY, token.to_s)

    def self.for_channel(ticket) = find_signed(ticket.to_s, purpose: StreamKit::CHANNEL)

    def active? = revoked_at.nil? && (ends_on.nil? || ends_on >= Time.zone.today)

    # An event already open goes on to its end, last screens too, when the access runs out in the middle of it; taken
    # away by an admin, it stops at once. So does everything of a suspended organizer, and a canceled event.
    def usable? # rubocop:disable Metrics/CyclomaticComplexity
      return false if event_organizer.suspended? || event&.canceled?

      active? || (revoked_at.nil? && event.present? && (!event.over? || just_over?))
    end

    def just_over? = (event.rounds.maximum(:finished_at) || event.end_time) > LAST_SCREENS.ago

    delegate :name, to: :event_organizer

    # The same link every time, until #new_link!.
    def overlay_token = generate_token_for(StreamKit::OVERLAY)

    def new_link! = update!(overlay_key: SecureRandom.hex(16), obs: {}, obs_seen_at: nil)

    def ticket = signed_id(expires_in: 1.day, purpose: StreamKit::CHANNEL)

    # Everyone looking at this stream (docks and OBS) asks for the news. It carries nothing else.
    def announce = StreamKit::Channel.broadcast_to(self, { v: version })

    # Under the row's lock: the number never goes back, or a dock would take the news for old ones.
    def changed!
      with_lock { update!(version: version + 1) }
      announce
    end

    def open? = event_id.present? || practice?

    def obs_on? = obs_seen_at.present? && obs_seen_at > OBS_QUIET.ago

    def brand_for(event = self.event) = Look.new(self, event)

    # The organizer's own settings, there from the first time they are asked for.
    def main_brand = brands.find_by(event_id: nil) || Brand.create_or_find_by!(kit: self, event_id: nil)
  end
end
