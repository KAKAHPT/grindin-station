# frozen_string_literal: true

# What the desk presses on a tournament, by the same addresses as the pages (round 1 taken back, a late player).
module DeskSteps
  def sign_in_desk(user = users(:organizer_user))
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end

  def make_event(players, **fields)
    form = { name: "Noite Privada", state: "registration_open", game_format: "commander", unlisted: "1",
             start_time: "2027-02-12T20:00", end_time: "2027-02-13T02:00", swiss_rounds_count: "", top_cut_size: "" }
    post organizer_tournaments_path, params: { tournament: form.merge(fields) }
    event = Tournament.order(:created_at).last
    add_names(event, Array.new(players) { |i| "Pessoa #{i + 1}" }) if players.positive?
    event
  end

  def start_event(players, **)
    event = make_event(players, **)
    step_to(event, "registration_closed")
    step_to(event, "swiss")
    event.reload
  end

  def add_names(event, names)
    post organizer_tournament_event_participants_path(event),
         params: { mode: "list", names: names.join("\n"), event_participant: { accepted_terms: "1" } }
  end

  def add_player(event, name, **)
    post organizer_tournament_event_participants_path(event),
         params: { mode: "manual", event_participant: { player_name: name, accepted_terms: "1" }, ** }
    event.event_participants.order(:created_at).last
  end

  def step_to(event, state) = patch(organizer_tournament_path(event), params: { tournament: { state: state } })
  def last_round(event) = Round.where(event_id: event.id).order(:number).last

  def press(event, action)
    patch organizer_tournament_round_path(event, last_round(event)), params: { round: { action: action } }
  end

  def undo_round(event) = delete(organizer_tournament_round_path(event, last_round(event)))
  def seated(round) = Seating.joins(:pod).where(pods: { round_id: round.id }).pluck(:event_participant_id)

  # Seat 1 wins every table given.
  def report_tables(event, pods = last_round(event).pods)
    pods.each do |pod|
      post organizer_tournament_round_pod_results_path(event, pod.round, pod),
           params: { result: { type: "Win", event_participant_id: pod.seatings.min_by(&:order).event_participant_id } }
    end
  end
end
