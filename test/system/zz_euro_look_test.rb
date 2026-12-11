# frozen_string_literal: true

require "application_system_test_case"

# Local look check (never committed): screenshots of the Euro pages on a computer and a phone.
class ZzEuroLookTest < ApplicationSystemTestCase
  include EuroTickets

  SHOTS = "/private/tmp/claude-501/s/718532991303/scratchpad/shots"
  REASON = "The date clashes with the Madrid open. Can you move it a week?"

  setup do
    euro_final_to(users(:player_one))
    @spain = euro_country_to(users(:player_two), country: "ES")
    @catalunya = euro_regional_to(users(:player_three), parent: @spain)
    @portugal = euro_country_to(users(:player_four), country: "PT")
    Euro::Championship.current.update!(seats: 400, season: "2027/28", city: "Roma", country: "IT",
                                       starts_on: Date.new(2028, 6, 3), ends_on: Date.new(2028, 6, 4),
                                       discord_url: "https://discord.gg/cedh-euro")
    euro_pool("ES", 30)
    euro_pool("PT", 20)
    @catalunya.update!(tickets: 10)
    euro_accepted(@spain, tickets: 6).event.update_columns(name: "Madrid cEDH Open", start_time: 9.days.from_now)
    euro_accepted(@catalunya, tickets: 4).event.update_columns(name: "Barcelona Winter Clash", start_time: 20.days.from_now)
    euro_accepted(@portugal, tickets: 8, state: :finished).event.update_columns(name: "Lisboa Invitational")
    a = Euro::Events::Submit.call(by: euro_access(users(:player_three)), event: named(@catalunya, "Girona Pods Weekend with a very long name indeed"), tickets: 3, note: "Our yearly open, 60 players last time.")
    a.update_columns(state_since: 4.days.ago)
    b = Euro::Events::Submit.call(by: euro_access(users(:player_two)), event: named(@spain, "Valencia Trophy"), tickets: 5)
    Euro::Events::SendBack.call(by: euro_access(users(:player_one)), euro_event: b, note: REASON)
    Euro::Events::Submit.call(by: euro_access(users(:player_four)), event: named(@portugal, "Porto Open"), tickets: 6, note: "Second edition.")
    named(@spain, "Sevilla Spring Cup")
    phase_three
  end

  def phase_three
    @bilbao = euro_finished(@catalunya, tickets: 3, players: 8)
    @bilbao.event.update_columns(name: "Tarragona Autumn Pods")
    placed = euro_placed(@bilbao)
    euro_qualified(@bilbao, :player_three, place: 1)
    euro_give(@bilbao, :player_three, placed[1])
    lisboa = Euro::Event.joins(:event).find_by(events: { name: "Lisboa Invitational" })
    lisboa.event.event_participants.order(:created_at).each_with_index { |one, i| one.update_columns(final_position: i + 1) }
    paid = euro_qualified(lisboa, :player_four, place: 1)
    Euro::Tickets::MarkPaid.call(by: euro_access(users(:player_one)), ticket: paid)
    other = euro_qualified(lisboa, :player_four, place: 2)
    Euro::TicketChanges::Ask.call(by: euro_access(users(:player_four)), ticket: other, kind: "replace",
                                  participant_id: euro_placed(lisboa)[2].id, note: "Cannot travel in June, family wedding.")
    names = ["Kinnan, Bonder Prodigy", "Thrasios, Triton Hero / Tymna the Weaver", "Kinnan, Bonder Prodigy"]
    Euro::Ticket.approved.each_with_index { |one, i| one.event_participant.update_columns(commander: names[i % 3]) }
    Euro::Ticket.approved.first.player.user.update_columns(visibility: "public")
    barcelona = Euro::Event.joins(:event).find_by(events: { name: "Barcelona Winter Clash" })
    Euro::TicketRequests::Ask.call(by: euro_access(users(:player_three)), euro_event: barcelona, amount: 2,
                                   note: "Registrations doubled since we were accepted.")
  end

  def named(role, name) = euro_tournament(role).tap { |event| event.update_columns(name: name) }

  def shot(name)
    sleep 0.4
    page.driver.browser.save_screenshot("#{SHOTS}/#{name}.png")
  end

  def full(name)
    height = page.evaluate_script("document.documentElement.scrollHeight")
    width = page.evaluate_script("window.innerWidth")
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: width, height: [height, 4000].min, deviceScaleFactor: 1, mobile: width < 600)
    shot(name)
  end

  def tour(prefix, user)
    sign_in_as(user)
    { "overview" => eurostaff_root_path, "events" => eurostaff_events_path, "tickets" => eurostaff_tickets_path,
      "qualified" => eurostaff_qualified_path }.each do |name, path|
      visit path
      full("#{prefix}-#{name}")
      wide = page.evaluate_script("document.documentElement.scrollWidth > window.innerWidth + 1")
      assert_not wide, "#{prefix}-#{name} scrolls sideways"
    end
  end

  def assert_no_sideways
    wide = page.evaluate_script("document.documentElement.scrollWidth > window.innerWidth + 1")
    assert_not wide, "#{current_url} scrolls sideways"
  end

  test "computer final" do
    page.driver.browser.manage.window.resize_to(1440, 900)
    tour("pc-final", users(:player_one))
    visit euro_path
    full("pc-public")
    visit euro_path(tab: "organizers")
    full("pc-organizers")
    visit euro_path(tab: "qualified")
    full("pc-qualified")
    assert_no_sideways
    visit euro_path(tab: "metagame")
    full("pc-metagame")
    assert_no_sideways
  end

  test "computer country" do
    page.driver.browser.manage.window.resize_to(1440, 900)
    tour("pc-country", users(:player_two))
  end

  test "computer regional" do
    page.driver.browser.manage.window.resize_to(1440, 900)
    tour("pc-regional", users(:player_three))
    visit eurostaff_event_give_path(@bilbao)
    full("pc-regional-give")
  end

  test "phone final" do
    use_phone_viewport
    tour("ph-final", users(:player_one))
    visit euro_path
    full("ph-public")
    visit euro_path(tab: "organizers")
    full("ph-organizers")
    visit euro_path(tab: "qualified")
    full("ph-qualified")
    assert_no_sideways
    visit euro_path(tab: "metagame")
    full("ph-metagame")
    assert_no_sideways
  end

  test "phone country" do
    use_phone_viewport
    tour("ph-country", users(:player_two))
  end
end
