# frozen_string_literal: true

require_relative "no_internet_computer"

# A small tournament being played, for the tests of emergency mode: round 1 out and its clock running.
module NoInternetEvent
  def running_event(players: 8, rounds: 3, cut: 4, **settings)
    event = TournamentBuilder.build(players: players, organizer: event_organizers(:standard_organizer))
    event.update_columns(swiss_rounds_count: rounds, top_cut_size: cut, seed: 11, **settings) # rubocop:disable Rails/SkipsModelValidations
    round = event.rounds.create!(type: SwissRound, number: 1)
    round.update_columns(published: true, started_at: 4.hours.ago) # rubocop:disable Rails/SkipsModelValidations
    Tournament.find(event.id)
  end

  # What a computer sends after playing on from now.
  def played_without_internet(event, seed: 1, limit: 10_000, **)
    computer = NoInternetComputer.new(event, seed: seed, **)
    computer.play(limit: limit).body
  ensure
    computer&.off!
  end

  def fingerprint(event) = NoInternet::Fingerprint.of(event)

  def sign_in(user)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    assert_response :redirect
  end

  # A person with that role in the event ("judge", "scorekeeper", …).
  def staff_member(event, role)
    suffix = SecureRandom.hex(3)
    User.create!(name: "#{role} #{suffix}", email_address: "#{role}-#{suffix}@example.com", password: "password123")
      .tap { |user| EventStaff.create!(event: event, user: user, role: role) }
  end
end
