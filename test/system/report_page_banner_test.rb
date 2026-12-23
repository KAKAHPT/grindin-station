# frozen_string_literal: true

require "application_system_test_case"

# The 1v1 Report result page (owner, 2026-12-23): its banner sat inside the form's narrow column, so from 768 px up the
# tournament's name came out a few letters per line. It has the banner of the other pages of the tournament now.
class ReportPageBannerTest < ApplicationSystemTestCase
  setup do
    organizer = event_organizers(:standard_organizer)
    @event = TournamentBuilder.build(players: 8, organizer: organizer, state: :swiss, format: "one_v_one")
    @event.update_columns(name: "Lisbon cEDH Open") # rubocop:disable Rails/SkipsModelValidations
    @event.event_participants.order(:created_at).first.update_columns(player_id: users(:player_one).player.id) # rubocop:disable Rails/SkipsModelValidations
    @event.rounds.create!(type: SwissRound, number: 1).update!(published: true, started_at: Time.current)
    sign_in_as(users(:player_one))
  end

  FACTS = <<~JS
    (() => { const name = document.createRange(); name.selectNodeContents(document.querySelector(".evhead-title"));
             return { lines: new Set([...name.getClientRects()].map((r) => Math.round(r.top))).size,
                      form: document.querySelector("main section").getBoundingClientRect().top }; })()
  JS

  teardown { page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride") }

  test "the name is on one line and the form is close under the banner" do
    pod = @event.rounds.last.pods.find { |table| table.event_participants.exists?(player: users(:player_one).player) }
    [[360, 780], [820, 1180], [1280, 800]].each do |width, height|
      page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride",
                                      width: width, height: height, deviceScaleFactor: 1, mobile: true)
      visit play_pod_report_new_path(@event.slug, pod)
      assert_selector ".evhead-title", text: "Lisbon cEDH Open"
      boxes = page.evaluate_script(FACTS)
      assert_equal 1, boxes["lines"], "the name's lines at #{width}"
      assert_operator boxes["form"], :<, 380, "the form's top at #{width}"
      assert_selector "[data-tabs-drawer-open]", text: "My table" if width == 360
    end
  end
end
