# frozen_string_literal: true

module Community
  # Invites players of an organizer's community to one of the events the person runs: the event's own invitation
  # (EventInvitation) and its e-mail. In an event open to anyone it is only the e-mail and the mark. Who is registered,
  # judges it, was invited, said no or takes none is left out, read under the organizer's and the event's locks, so two
  # clicks invite and mail each player once. Returns how many were sent.
  class Invite
    # Who gets one and why the others do not, as accounts.
    List = Data.define(:to_invite, :registered, :judging, :invited, :declined, :not_taking)

    PER_DAY = 500
    ACTION = "community_invited"

    class << self
      def call(organizer:, by:, event:, player_ids:) = new(organizer, by, event).call(player_ids)

      # What the window says before sending: a List, or refused as the sending would be.
      def preview(organizer:, by:, event:, player_ids:) = new(organizer, by, event).preview(player_ids)

      # The tournaments a person can invite to: those they own or organize as staff, open for registration and not over,
      # soonest first.
      def events(person) = taking(run_by(person)).order(:start_time, :id)

      def run_by(person)
        staffed = Tournament.where(id: EventStaff.where(user_id: person.id, role: "organizer").select(:event_id))
        person.organizer? ? staffed.or(Tournament.where(event_organizer_id: person.event_organizer.id)) : staffed
      end

      # As Event#registration_over? says it; the page of a suspended organizer's event opens for nobody.
      def taking(events)
        events.not_suspended.where(state: "registration_open")
          .where("events.date_tba OR events.end_time IS NULL OR events.end_time >= ?", Time.current)
      end
    end

    def initialize(organizer, person, event)
      @organizer = organizer
      @person = person
      @event = event
    end

    def call(player_ids)
      created = Community.in_turn(@organizer, @person) { @event.with_lock(Round::STEP_LOCK) { invite(player_ids) } }
      mails = created.map { |invitation| InvitationsMailer.invited(invitation, organizer: @organizer) }
      ActionMailer.deliver_all_later(mails)
      created.size
    end

    def preview(player_ids)
      Community.check!(@organizer, @person)
      check_event!
      accounts = Community.accounts(@organizer, player_ids)
      answers = Answers.new([@event], accounts.map(&:id))
      groups = accounts.group_by { |user| answers.of(@event.id, user.id) || without_answer(user) }
      List.new(**List.members.index_with { |group| groups.fetch(group, []) })
    end

    private

    def without_answer(user) = Community.takes?(user) ? :to_invite : :not_taking

    def invite(player_ids)
      accounts = preview(player_ids).to_invite
      return [] if accounts.empty?
      raise Refused.new(:day_limit, count: left) if accounts.size > left

      write(accounts).tap do |created|
        Audit.record(ACTION, actor: @person, subject: @organizer, event: @event, count: created.size)
      end
    end

    def check_event!
      raise Refused, :not_yours unless self.class.run_by(@person).exists?(@event.id)
      raise Refused, :event_closed unless self.class.taking(Tournament.all).exists?(@event.id)
    end

    # The audit remembers the invitations taken back since.
    def left
      sent = AuditEvent.for_action(ACTION).where(subject: @organizer, created_at: DAY.ago..)
        .sum(Arel.sql("(data ->> 'count')::integer"))
      [PER_DAY - sent, 0].max
    end

    # One insert; somebody the event's own Invitations tab invited in the same instant is skipped by the unique index.
    def write(accounts)
      shared = { event_id: @event.id, invited_by_id: @person.id, from_community: true }
      rows = accounts.map { |user| { user_id: user.id, **shared } }
      added = EventInvitation.insert_all(rows, unique_by: %i[event_id user_id], returning: :id) # rubocop:disable Rails/SkipsModelValidations
      EventInvitation.where(id: added.rows.flatten).preload(:user, :event).to_a
    end
  end
end
