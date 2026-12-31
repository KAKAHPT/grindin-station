# frozen_string_literal: true

module Organizers
  class Community
    # The tickets of the organizer's Road to Euro qualifiers whose holders can be picked (Road::Tickets.open?), one row
    # each: those still to choose first, the soonest deadline on top, then those given, newest tournament first.
    class EuroTickets
      # name: the holder's, nil while the ticket is to be chosen. person: their account, only when the organizer can
      # open its profile. chosen_by: :you, :person (chooser is their name) or :grindin. days_left: until Grindin gives
      # it, nil without a deadline. can_choose: the viewer opens the event's holders card.
      Row =
        Data.define(:event, :number, :player_id, :name, :person, :chosen_by, :chooser, :days_left, :can_choose) do
          def given? = !name.nil?
        end
      HOLDER = { event_participant: { player: { user: ::Rankings::Board::AVATAR } } }.freeze

      def initialize(community)
        @community = community
      end

      delegate :any?, :size, to: :rows

      def rows = @rows ||= to_choose_rows + given_rows

      def set = rows.count(&:given?)
      def to_choose = rows.size - set

      # { player id => tickets held }
      def held = @held ||= rows.filter_map(&:player_id).tally

      private

      def organizer = @community.organizer

      def to_choose_rows
        waiting = events.sort_by { |event| [days_left(event) ? 0 : 1, event.road_due_at.to_i, event.start_time] }
        waiting.flat_map do |event|
          ((1..event.road_ticket_count).to_a - event.road_tickets.map(&:number)).map { |number| empty(event, number) }
        end
      end

      def given_rows
        events.sort_by { |event| -event.start_time.to_i }
          .flat_map { |event| event.road_tickets.sort_by(&:number).map { |ticket| given(event, ticket) } }
      end

      def empty(event, number)
        Row.new(event: event, number: number, player_id: nil, name: nil, person: nil, chosen_by: nil, chooser: nil,
                days_left: days_left(event), can_choose: can_choose?(event))
      end

      def given(event, ticket)
        player = ticket.event_participant.player
        Row.new(event: event, number: ticket.number, player_id: player.id, name: player.name, days_left: nil,
                person: (player.user if player.user && @community.visibility.open?(player.user)),
                can_choose: can_choose?(event), **chosen(ticket.given_by))
      end

      def chosen(user)
        return { chosen_by: :grindin, chooser: nil } if user.nil?

        mine = user.id == organizer.user_id
        { chosen_by: mine ? :you : :person, chooser: (user.display_name unless mine) }
      end

      # As the card of the dashboard: none before the tournament ends here nor once Grindin gave what it could.
      def days_left(event)
        return if event.road_due_at.nil? || event.road_auto_given_at || !event.finished?

        ::Road::Due.days_left(event)
      end

      def can_choose?(event) = event.event_organizer_id == organizer.id || staffed.include?(event.id)

      def staffed
        @staffed ||= EventStaff.where(user_id: organizer.user_id, role: "organizer", event_id: events.map(&:id))
          .pluck(:event_id).to_set
      end

      def events
        @events ||=
          if Features.on?(:road)
            ::Road::Due.qualifiers.organized_by(organizer.id).includes(road_tickets: [:given_by, HOLDER])
              .select { |event| ::Road::Tickets.open?(event) }
          else
            []
          end
      end
    end
  end
end
