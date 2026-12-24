# frozen_string_literal: true

module NoInternet
  # The copy of one running tournament a laptop needs to go on without internet, as plain JSON values: the settings the
  # pairing reads, the players by the name the event shows, rounds, tables, seats and results. Nothing else leaves the
  # site: no e-mail, account, decklist, payment, note or waiting list. offline/engine.rb reads it.
  module Snapshot
    extend self

    # Grows when the copy's shape changes; the engine refuses another one (Offline::VERSION).
    VERSION = 1

    EVENT = %w[id name type format state seed points_win points_draw points_loss points_bye swiss_rounds_count
               top_cut_size pairing_mode uneven_field top_cut_timeout_rule round_minutes top_cut_round_minutes].freeze
    PARTICIPANT = %w[id dropped fixed_table].freeze
    ROUND = %w[number type published started_at finished_at].freeze
    POD = %w[number size extra_time disputed review_requested_at].freeze

    # fingerprint: the site's own, asked apart, so the laptop's self test compares two separate readings.
    def build(event)
      copy =
        in_one_view do
          event = Tournament.find(event.id)
          { version: VERSION, taken_at: Time.current, fingerprint: Fingerprint.of(event),
            event: event.attributes.slice(*EVENT), participants: participants(event), rounds: rounds(event) }
        end
      JSON.parse(copy.to_json)
    end

    private

    # The tournament as it was at one moment: a result written between two of the questions would give a copy whose code
    # does not fit it, which no computer can open. Inside a transaction already open (KeepAsPlayed, a test) it is that
    # one's view.
    def in_one_view(&block)
      return yield if ActiveRecord::Base.lease_connection.transaction_open?

      ActiveRecord::Base.transaction(isolation: :repeatable_read, &block)
    end

    def participants(event)
      event.event_participants.where(waitlisted: false, left_waitlist: false).includes(:event, player: :user)
        .order(:id).map { |participant| participant.attributes.slice(*PARTICIPANT).merge("name" => participant.name) }
    end

    def rounds(event)
      event.rounds.order(:number).preload(:results, pods: :seatings).map do |round|
        round.attributes.slice(*ROUND).merge(
          "pods" => round.pods.sort_by(&:number).map { |pod| table(pod) },
          "results" => round.results.map { |result| { "player" => result.event_participant_id, "type" => result.type } }
        )
      end
    end

    # Seats by number: the player at seat 1 first.
    def table(pod)
      seats = pod.seatings.sort_by(&:order).map { |seat| [seat.order, seat.event_participant_id] }
      pod.attributes.slice(*POD).merge("seats" => seats)
    end
  end
end
