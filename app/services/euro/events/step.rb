# frozen_string_literal: true

module Euro
  module Events
    # One step of a request along the chain (send on, accept, send back, decline, withdraw, send again). Each step
    # says who may take it and from which states; this class does what they share: the lock, the note, the thread,
    # the audit and the bell notice. A step the rules say no to raises Euro::Refused and changes nothing.
    class Step
      REASON = false # a written reason (10 to 1000 characters) is required
      NOTICE = nil   # the bell notice's kind

      def self.call(by:, euro_event:, note: nil, tickets: nil)
        new(by, euro_event, note, tickets).call
      end

      def initialize(by, entry, note, tickets)
        @by = by
        @entry = entry
        @note = note
        @tickets = tickets
      end

      def call
        Championship.current.with_lock do
          @entry.reload
          check
          apply
          record
        end
        @entry
      end

      private

      attr_reader :by, :entry

      def kind = self.class::KIND
      def needs_tournament? = true

      def check
        raise Refused, :not_allowed unless self.class::FROM.include?(entry.state) && allowed?
        raise Refused, :tournament_gone if needs_tournament? && entry.tournament_gone?

        @note = Message.note!(@note, required: self.class::REASON)
        @tickets = Tickets::Amount.read(@tickets, least: 1) if @tickets.present?
      end

      def move(state, **changes)
        entry.update!(state: state, state_since: Time.current, **changes)
      end

      # The person a waiting request waits for: the Final TO, or the country TO above its regional TO.
      def holder?
        return true if by.site_admin?
        return by.final? if entry.with_final?

        by.role.present? && by.role.id == entry.role.parent_id
      end

      def submitter? = by.role.present? && by.role.id == entry.role_id

      def record
        Message.write!(subject: entry, by: by, kind: kind, body: @note)
        audit
        Notify.create_for(recipients, kind: self.class::NOTICE, subject: entry) if self.class::NOTICE
      end

      def audit
        Audit.record("euro_event_#{kind}", actor: by.user, subject: entry, event: entry.event, state: entry.state,
                                           tickets: entry.tickets)
      end

      # Who hears about it: whoever holds the request now, or the TO who submitted it.
      def recipients = entry.pending? && !entry.sent_back? ? Chain.holders(entry) : [entry.role.user_id]
    end
  end
end
