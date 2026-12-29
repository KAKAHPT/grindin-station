# frozen_string_literal: true

require "test_helper"

# Save on a circuit's banner; saved ones stand over the events on the Saved tab of /my-events, for that person alone.
class SavedCircuitsControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength -- one test per rule
  setup do
    @organizer = event_organizers(:standard_organizer)
    @user = users(:player_one)
    @circuit = Circuit.create!(name: "Northern League", event_organizer: @organizer)
  end

  def sign_in(user = @user)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end

  test "saving and unsaving a circuit" do
    sign_in
    post circuit_save_path(@circuit), as: :turbo_stream
    assert_response :success
    assert SavedCircuit.exists?(user: @user, circuit: @circuit)
    assert_match %(targets="[data-save-circuit=&quot;#{@circuit.id}&quot;]"), response.body
    assert_match 'aria-pressed="true"', response.body

    delete circuit_save_path(@circuit), as: :turbo_stream
    assert_not SavedCircuit.exists?(user: @user, circuit: @circuit)
    assert_match 'aria-pressed="false"', response.body
  end

  test "saving twice keeps one row, and without Turbo it goes back to the page" do
    sign_in
    2.times { post circuit_save_path(@circuit), headers: { "HTTP_REFERER" => circuit_url(@circuit) } }
    assert_redirected_to circuit_url(@circuit)
    assert_equal 1, SavedCircuit.where(user: @user, circuit: @circuit).count
  end

  test "a visitor is sent to sign in and comes back to the circuit" do
    get circuit_path(@circuit)
    assert_select "[data-save-circuit='#{@circuit.id}'] a[href=?]",
                  new_session_path(return_to: circuit_path(@circuit))
    post circuit_save_path(@circuit)
    assert_redirected_to new_session_path
    assert_equal 0, SavedCircuit.count
  end

  test "an unknown circuit, and any while circuits are off, answer 404" do
    sign_in
    post circuit_save_path("nothing"), as: :turbo_stream
    assert_response :not_found
    Features.switch!(:circuits, false)
    post circuit_save_path(@circuit), as: :turbo_stream
    assert_response :not_found
  end

  test "the button is on both tabs of the circuit, pressed once saved, and says nothing to anybody else" do
    SavedCircuit.create!(user: @user, circuit: @circuit)
    sign_in
    [circuit_path(@circuit), metagame_circuit_path(@circuit)].each do |path|
      get path
      assert_select "[data-circuit-hero] [data-save-circuit] button[aria-pressed=true][aria-label=Saved]", 1
    end
    get profile_path(@user.handle)
    assert_select "body", text: /Northern League/, count: 0
  end

  test "Saved lists the circuits over the events, the one with the soonest event first" do
    other = Circuit.create!(name: "Atlantic Series", event_organizer: @organizer)
    TournamentBuilder.build(players: 0, organizer: @organizer, state: :registration_open)
      .update!(name: "Stage 7", circuit: @circuit, address: "Rua 1, Porto",
               start_time: 9.days.from_now, end_time: 10.days.from_now)
    [@circuit, other].each { |circuit| SavedCircuit.create!(user: @user, circuit: circuit) }
    SavedEvent.create!(user: @user, event: @circuit.events.first)
    sign_in
    get my_events_path(show: "saved")

    assert_equal(["Northern League", "Atlantic Series"], css_select("[data-saved-circuit] h3").map { |h| h.text.strip })
    assert_select "[data-saved-circuit='#{@circuit.id}'] a[href=?]", circuit_path(@circuit)
    assert_select "[data-saved-circuit='#{@circuit.id}'] p",
                  text: "Next: Porto, #{I18n.l(9.days.from_now, format: '%a %-d %b')}"
    assert_select "[data-saved-circuit='#{other.id}'] p", text: @organizer.name
    assert_select "[data-my-tabs] a", text: "Saved (3)"
    assert_equal(%w[Circuits Events], css_select("[data-saved-title]").map { |h| h.text.strip })
  end

  test "the search narrows the circuits too, and only what is empty says so" do
    SavedCircuit.create!(user: @user, circuit: @circuit)
    sign_in
    get my_events_path(show: "saved")
    assert_select "[data-saved-circuit]", 1
    assert_select "[data-my-none]", 0
    get my_events_path(show: "saved", q: "northern")
    assert_select "[data-saved-circuit]", 1
    get my_events_path(show: "saved", q: "zzz")
    assert_select "[data-saved-circuit]", 0
    assert_select "[data-my-none]", 1
  end

  test "someone with only a saved circuit has the page's lists, not the empty page" do
    lonely = User.create!(name: "Lonely", email_address: "lonely@example.com", password: "password123")
    SavedCircuit.create!(user: lonely, circuit: @circuit)
    sign_in(lonely)
    get my_events_path
    assert_select "[data-my-tabs] a", text: "Saved (1)"
    assert_select "[data-list-empty]", 0
  end

  test "the notice names the circuit the person saved, and none once the event is in another" do
    SavedCircuit.create!(user: @user, circuit: @circuit)
    event = TournamentBuilder.build(players: 0, organizer: @organizer, state: :registration_open)
    event.update!(name: "Stage 7", circuit: @circuit)
    Notify.create_for([@user.id], kind: "saved_circuit_event", subject: event)
    sign_in
    get notifications_path
    assert_select "#notifications_page", text: /New in Northern League: Stage 7\./
    event.update!(circuit: Circuit.create!(name: "Atlantic Series", event_organizer: @organizer))
    get notifications_path
    assert_select "#notifications_page", text: /New in a circuit you saved: Stage 7\./
  end

  test "with circuits off, Saved has none" do
    SavedCircuit.create!(user: @user, circuit: @circuit)
    Features.switch!(:circuits, false)
    sign_in
    get my_events_path(show: "saved")
    assert_select "[data-saved-circuit]", 0
    assert_select "[data-my-tabs] a", text: "Saved (0)"
  end

  test "a deleted account keeps nothing saved" do
    SavedCircuit.create!(user: @user, circuit: @circuit)
    SavedEvent.create!(user: @user, event: events(:medium_tournament))
    Accounts::Anonymize.call(user: @user)
    assert_equal [0, 0], [@user.saved_circuits.count, @user.saved_events.count]
  end
end
