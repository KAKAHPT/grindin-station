# frozen_string_literal: true

require "test_helper"

# The organizers line on the public circuit page (owner, 2026-12-20): above the circuit's info, the host's and the
# partners' logos with See all, which opens each one beside its role, name and profile link. No partner, no line.
class CircuitPartnersTest < ActionDispatch::IntegrationTest
  setup do
    @host = event_organizer_with_handle(event_organizers(:standard_organizer))
    @circuit = circuits(:standard_circuit)
    @circuit.update!(event_organizer: @host)
    @stage = Tournament.create!(name: "Stage 1", event_organizer: @host, circuit: @circuit, state: :registration_open,
                                start_time: 10.days.from_now, end_time: 10.days.from_now + 8.hours)
  end

  teardown { Features.settings = nil }

  test "without a partner the page has no organizers line" do
    get circuit_path(@circuit)

    assert_response :success
    assert_select "[data-circuit-partners]", 0
    assert_select "[data-circuit-organizer]", 1
  end

  test "a staff organizer shows as a partner after the host" do
    lisboa = partner("Lisboa cEDH")

    get circuit_path(@circuit)

    assert_select "[data-circuit-partners]" do
      assert_select "[data-partner-logo]", 2
      assert_select "[data-partner-logo]:first-child[data-host]", 1
      assert_select "summary", text: /1 host · 1 partner/
      assert_select "[data-partner-card]", 2
      assert_select "[data-partner-card][data-host]", text: /Host/
      assert_select "[data-partner-card]:not([data-host])", text: /Partner.*Lisboa cEDH/m
      assert_select "a[data-partner-profile][href='#{organizer_profile_path(lisboa.user.handle)}']",
                    text: "See organizer profile"
    end
    assert_select "[data-circuit-organizer]", 0, "the Organizers row already names the host"
  end

  test "the line sits above the circuit's info" do
    partner("Lisboa cEDH")

    get circuit_path(@circuit)

    assert_operator response.body.index("data-circuit-partners"), :<, response.body.index("data-circuit-points")
  end

  test "the profile link keeps the page's language and the summary hides no name from screen readers" do
    lisboa = partner("Lisboa cEDH")

    get circuit_path(@circuit, locale: "pt")

    assert_select "a[data-partner-profile][href='#{organizer_profile_path(lisboa.user.handle, locale: 'pt')}']"
    assert_select "[data-circuit-partners] summary[aria-label]", 0
  end

  test "a suspended host has no profile link" do
    # A suspended organizer's events leave the lists, so the line stands on a partner's own event in the circuit
    # (joined through an approved request; set straight here).
    lisboa = partner("Lisboa cEDH")
    open = Tournament.create!(name: "Lisboa Open", event_organizer: lisboa, state: :registration_open,
                              start_time: 20.days.from_now, end_time: 20.days.from_now + 8.hours)
    open.update_attribute(:circuit_id, @circuit.id) # rubocop:disable Rails/SkipsModelValidations
    @host.update!(suspended_at: Time.current)

    get circuit_path(@circuit)

    assert_select "[data-partner-card][data-host] [data-partner-profile]", 0
    assert_select "[data-partner-card]:not([data-host]) [data-partner-profile]", 1
  end

  test "with the organizers module off there are no profile links" do
    partner("Lisboa cEDH")
    Features.settings = Features::NAMES.index_with { |name| name != :organizers }

    get circuit_path(@circuit)

    assert_select "[data-partner-card]", 2
    assert_select "[data-partner-profile]", 0
  end

  test "in Portuguese" do
    partner("Lisboa cEDH")

    get circuit_path(@circuit, locale: "pt")

    assert_select "[data-circuit-partners]" do
      assert_select "summary", text: /Organizadores.*1 anfitrião · 1 parceiro.*Ver todos/m
      assert_select "[data-partner-card][data-host]", text: /Anfitrião/
      assert_select "[data-partner-card]:not([data-host])", text: /Parceiro/
      assert_select "a[data-partner-profile]", text: "Ver perfil do organizador"
    end
  end

  private

  def event_organizer_with_handle(organizer)
    organizer.user.update!(handle: "host-org") if organizer.user.handle.blank?
    organizer
  end

  def partner(name)
    handle = name.parameterize
    user = User.create!(name: name, handle: handle, email_address: "#{handle}@example.com", password: "password123")
    EventStaff.create!(event: @stage, user: user, role: "organizer")
    EventOrganizer.create!(user: user, name: name)
  end
end
