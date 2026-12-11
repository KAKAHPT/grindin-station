# frozen_string_literal: true

module Euro
  # One step of a climbing request (more tickets, replacing a qualified player). Each step says who may take it
  # and from which states; this class does what they share: the lock, the note, the thread, the audit and the bell
  # notice. A step the rules say no to raises Euro::Refused and changes nothing.
  class RequestStep
    REASON = false # a written reason (10 to 1000 characters) is required
    NOTICE = nil   # the bell notice's kind

    def self.call(by:, request:, note: nil, amount: nil)
      new(by, request, note, amount).call
    end

    def initialize(by, request, note, amount)
      @by = by
      @request = request
      @note = note
      @amount = amount
    end

    def call
      Championship.current.with_lock do
        ActiveRecord::Base.transaction(requires_new: true) do
          request.reload
          check
          apply
          record
        end
      end
      request
    end

    private

    attr_reader :by, :request

    def entry = request.euro_event
    def kind = self.class::KIND
    def needs_tournament? = true

    def check
      raise Refused, :not_allowed unless self.class::FROM.include?(request.state) && allowed?
      raise Refused, :tournament_gone if needs_tournament? && entry.tournament_gone?

      @note = Message.note!(@note, required: self.class::REASON)
    end

    def move(state, **changes)
      request.update!(state: state, state_since: Time.current, **changes)
    end

    # The person a waiting request waits for: the Final TO, or the country TO above its regional TO.
    def holder?
      return by.final? if request.with_final?

      by.role.present? && by.role.id == request.role.parent_id
    end

    def asker? = by.role.present? && by.role.id == request.role_id

    def record
      Message.write!(subject: request, by: by, kind: kind, body: @note)
      audit
      Notify.create_for(recipients, kind: self.class::NOTICE, subject: request) if self.class::NOTICE
    end

    def audit
      Audit.record("#{self.class::AUDIT}_#{kind}", actor: by.user, subject: request, event: entry.event,
                                                   state: request.state, **audit_data)
    end

    def audit_data = {}

    # Who hears about it: whoever holds the request now, or the TO who asked.
    def recipients = request.open? ? Chain.holders(request) : [request.role.user_id]
  end
end
