# frozen_string_literal: true

# A player and a judge with events of known dates and places, for the profile's browser tests.
module ProfilePeople
  def profile_person(name, **)
    handle = name.parameterize.first(20).chomp("-")
    User.create!(name: name, handle: handle, email_address: "#{name.parameterize}@example.com",
                 password: "password123", visibility: "public", **)
  end

  def attach_banner(user)
    user.banner.attach(io: file_fixture("cover2.jpg").open, filename: "cover2.jpg", content_type: "image/jpeg")
  end

  # A finished tournament of four with one swiss round drawn; the person ended in that place.
  def profile_event(user, name, date, position:, commander: nil)
    event = TournamentBuilder.build(players: 3, organizer: event_organizers(:standard_organizer), state: :swiss)
    me = event.event_participants.create!(player: user.player, accepted_terms: true, commander: commander)
    event.update_columns(name: name, start_time: date.to_time.change(hour: 14)) # rubocop:disable Rails/SkipsModelValidations
    event.rounds.create!(type: SwissRound, number: 1)
    TournamentBuilder.play_round!(event, winners: { 1 => :draw })
    me.update_columns(final_position: position) # rubocop:disable Rails/SkipsModelValidations
    event.update_column(:state, :finished) # rubocop:disable Rails/SkipsModelValidations
  end

  def profile_league(user, name, date, position:)
    league = LeagueBuilder.build(players: 3, organizer: event_organizers(:standard_organizer), state: :finished,
                                 name: name, start_time: date.to_time.change(hour: 14))
    league.event_participants.create!(player: user.player, accepted_terms: true)
      .update_columns(final_position: position) # rubocop:disable Rails/SkipsModelValidations
  end

  def judged_event(user, name, date, head: false)
    event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: :finished)
    event.update_columns(name: name, start_time: date.to_time.change(hour: 14)) # rubocop:disable Rails/SkipsModelValidations
    EventStaff.create!(event: event, user: user, role: "judge").tap { |row| row.mark_head_judge!(true) if head }
    event
  end
end
