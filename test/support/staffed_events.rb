# frozen_string_literal: true

# Four events the signed-in player works at, for the tests of /my-events.
module StaffedEvents
  extend ActiveSupport::Concern

  NAMES = ["Late", "Soon", "To be announced",
           "cEDH PT Nationals 2027 - Weatherlight Games & Collectibles Invitational"].freeze
  DAYS = [20, 5, 1, 30].freeze

  included do
    setup do
      @user = users(:player_one)
      @events = NAMES.zip(DAYS).map { |name, days| staffed_event(name, days.days.from_now) }
      sign_in_as(@user)
    end
  end

  private

  def staffed_event(name, start)
    event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                    state: :registration_open)
    event.update!(name: name, address: "Rua 1, Vila Nova de Gaia", date_tba: name == "To be announced",
                  start_time: start, end_time: start + 8.hours)
    EventStaff.create!(event: event, user: @user, role: "scorekeeper")
    event
  end
end
