# frozen_string_literal: true

module Road
  # The holders' deadline of a Road to Euro qualifier (owner, 2026-12-16): once it is finished with a ticket still
  # empty, its organizers have PICK_DAYS days to pick, told once by the bell.
  module Due
    extend self

    # One card on the Organizer dashboard: kind :due (finished, a deadline running), :left (Grindin gave the tickets
    # and some are still empty; left = how many) or :by_hand (not finished on the site and past its last day);
    # left is the days to the deadline for :due.
    Card = Data.define(:event, :kind, :left)

    # Listed qualifiers: a multiplayer tournament with tickets, not taken off, not a draft or canceled.
    def qualifiers
      Tournament.where(format: "multiplayer", road_excluded: false).where.not(road_ticket_count: nil)
        .where.not(state: Event::HIDDEN_STATES)
    end

    # The cards of the qualifiers the user owns or staffs as organizer that still have an empty ticket: deadlines
    # first (soonest first), then the by-hand ones by their last day.
    def for(user)
      cards = mine(user).filter_map { |event| card(event) }
      cards.sort_by { |card| [card.kind == :by_hand ? 1 : 0, card_date(card)] }
    end

    # Starts the deadline of a finished qualifier with an empty ticket and no deadline yet, and tells its organizers
    # (an earlier by-hand notice said there was no deadline, so this one is sent too). True when it set the deadline.
    # Nothing while the module is off or the event is not listed on the Road. Locks a copy of the row: the caller's
    # record (a tournament being saved, whose saved changes the Settings audit still reads) is left as it is.
    def start(event)
      return false unless Features.on?(:road) && event.road_listed? && event.state.to_s == "finished"

      locked(event) do |copy|
        next false unless due?(copy)

        begin_deadline(copy)
        true
      end
    end

    def due?(event) = event.road_due_at.nil? && event.road_tickets_left.positive?

    def begin_deadline(event)
      event.update_columns(road_due_at: PICK_DAYS.days.from_now, road_notified_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      Notify.organizers(event, kind: "road_tickets_due", subject: event)
    end

    # A qualifier not finished on the site whose last day has passed: its organizers are told once to fill the
    # holders in by hand (they get no deadline: Grindin knows no standings). True when it told them.
    def tell_by_hand(event)
      return false unless Features.on?(:road) && event.road_listed? && event.state.to_s != "finished"

      locked(event) do |copy|
        next false unless copy.road_notified_at.nil? && by_hand?(copy)

        copy.update_columns(road_notified_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
        Notify.organizers(copy, kind: "road_tickets_by_hand", subject: copy)
        true
      end
    end

    # Gone by without being run here (never while a swiss or a top cut is still being played) with a ticket empty.
    def by_hand?(event) = event.road_gone_by? && event.road_tickets_left.positive?

    # Yields a fresh copy of the event's row, locked for the block.
    def locked(event)
      Tournament.transaction { yield Tournament.lock.find(event.id) }
    end

    def mine(user)
      staffed = qualifiers.where(id: EventStaff.where(user_id: user.id, role: "organizer").select(:event_id))
      owned = user.event_organizer && qualifiers.where(event_organizer: user.event_organizer)
      (owned ? owned.or(staffed) : staffed).includes(:road_tickets).to_a
    end

    def card(event)
      return if event.road_tickets_left.zero?
      return by_hand_card(event) unless event.state.to_s == "finished"
      return Card.new(event: event, kind: :left, left: event.road_tickets_left) if event.road_auto_given_at
      return if event.road_due_at.nil?

      Card.new(event: event, kind: :due, left: days_left(event))
    end

    def by_hand_card(event)
      Card.new(event: event, kind: :by_hand, left: event.road_tickets_left) if by_hand?(event)
    end

    def card_date(card)
      card.kind == :by_hand ? card.event.road_last_day.to_time : (card.event.road_due_at || Time.current)
    end

    # Whole days left to pick, rounded up, never under 1.
    def days_left(event)
      [((event.road_due_at - Time.current) / 1.day).ceil, 1].max
    end
  end
end
