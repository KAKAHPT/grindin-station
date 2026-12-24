# frozen_string_literal: true

# A Stream Kit with its organizer, a tournament being played and a dock, for the kit's tests.
module StreamKitTestHelper
  HEADERS = { "X-Stream-Kit" => "dock" }.freeze

  def stream_kit(organizer = event_organizers(:standard_organizer), **)
    StreamKit::Kit.create!(event_organizer: organizer, **)
  end

  # A tournament with its first swiss round published and started.
  def streamed_tournament(players: 8, organizer: event_organizers(:standard_organizer), started: true)
    tournament = TournamentBuilder.build(players: players, organizer: organizer)
    tournament.update_columns(swiss_rounds_count: 3, top_cut_size: 4) # rubocop:disable Rails/SkipsModelValidations
    round = tournament.rounds.create!(type: SwissRound, number: 1)
    round.update!(published: true, started_at: (Time.current if started))
    tournament.reload
  end

  def command(kit, name, by: nil, **params)
    StreamKit::Command.call(kit.reload, name, { rev: StreamKit::Stage.of(kit)["rev"], **params }, by: by)
  end

  def live(kit) = StreamKit::LiveState.new(StreamKit::Kit.find(kit.id)).to_h

  def dock_sign_in(user, password: "password123")
    post stream_dock_session_path, params: { email: user.email_address, password: password }, headers: HEADERS,
                                   as: :json
  end

  def dock_send(path, **params) = post("/stream/dock/#{path}", params: params, headers: HEADERS, as: :json)

  def dock_act(name, **params) = dock_send("act", do: name, rev: json.dig("state", "rev"), **params)

  def json = response.parsed_body
end
