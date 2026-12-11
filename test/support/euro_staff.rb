# frozen_string_literal: true

# People of the European Championship for tests: an organizer account per TO, then the roles.
module EuroStaff
  def euro_sign_in(user)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end

  def euro_organizer(user)
    user.event_organizer || EventOrganizer.create!(user: user)
  end

  def euro_final_to(user = users(:player_one))
    Euro::Role.create!(user: user, role: "final_to")
  end

  def euro_country_to(user = users(:player_two), country: "ES")
    Euro::Role.create!(user: user, role: "country_to", country: country, event_organizer: euro_organizer(user))
  end

  def euro_regional_to(user = users(:player_three), parent: nil, region: "Catalunya")
    parent ||= Euro::Role.active.country_tos.first || euro_country_to
    Euro::Role.create!(user: user, role: "regional_to", country: parent.country, region: region, parent: parent,
                       event_organizer: euro_organizer(user))
  end
end

# The championship's circuit for tests: seats, pools, shares and tournaments to submit.
module EuroCircuit
  include EuroStaff

  def euro_access(user) = Euro::Access.new(user)

  def euro_seats(seats)
    Euro::Championship.current.tap { |championship| championship.update!(seats: seats) }
  end

  def euro_pool(country, tickets)
    Euro::CountryPool.find_or_initialize_by(country: country).tap { |pool| pool.update!(tickets: tickets) }
  end

  # A visible multiplayer tournament of the TO's own organizer account.
  def euro_tournament(role, state: :registration_open, players: 4)
    TournamentBuilder.build(players: players, organizer: role.event_organizer, state: state)
  end

  # An event already accepted into the circuit with that many tickets (no chain walked).
  def euro_accepted(role, tickets:, state: :registration_open)
    Euro::Event.create!(event: euro_tournament(role, state: state), role: role, country: role.country,
                        tickets_asked: tickets, tickets: tickets, state: "accepted", state_since: Time.current)
  end
end
