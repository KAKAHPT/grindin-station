# frozen_string_literal: true

module Leagues
  # The organizer or a judge suspends a league player from opening or joining tables until a time, with a reason the
  # player sees (owner on a phone, 2026-12-21). Games already played, or the table they sit at, stay; it ends by
  # itself at that time (EventParticipant#suspended?) or by Lift. Audited and told to the player under the bell.
  class Suspend
    class Refused < StandardError; end

    MAX_DAYS = 365
    REASON_MAX = 300
    OPEN_STATES = %w[registration_open registration_closed play closing closed].freeze

    def self.call(**) = new(**).call

    def initialize(league:, participant:, until_at:, reason:, by:)
      @league = league
      @participant = participant
      @until_at = until_at
      @reason = reason.to_s.squish
      @by = by
    end

    def call
      refuse!
      @participant.update!(suspended_until: @until_at, suspension_reason: @reason)
      Audit.record(:league_player_suspended, actor: @by, subject: @participant, event: @league,
                                             participant_id: @participant.id, until: @until_at.iso8601)
      Notify.create_for([@participant.player&.user_id], kind: "league_suspended", subject: @participant)
      @participant
    end

    private

    def refuse!
      raise Refused, "not_enrolled" unless @participant.event_id == @league.id && @participant.playing?
      raise Refused, "league_over" unless @league.state.in?(OPEN_STATES)
      raise Refused, "reason" if @reason.blank? || @reason.length > REASON_MAX
      raise Refused, "until" unless until_fits?
    end

    def until_fits?
      @until_at.present? && @until_at > Time.current && @until_at <= MAX_DAYS.days.from_now
    end
  end
end
