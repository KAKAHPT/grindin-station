# frozen_string_literal: true

require_relative "no_internet_event"
require_relative "cut_line"

# What a person does on the emergency page, for its system tests. The browser goes to the site through a line that can
# be cut (CutLine), files go to a folder of the test's own, and @event is what the test runs.
module NoInternetPageSteps # rubocop:disable Metrics/ModuleLength -- everything a hand does there
  include ActiveJob::TestHelper
  include NoInternetEvent

  # Everything the page kept, as it would be sent.
  KEPT = <<~JS
    const [id, done] = arguments
    import("no_internet/store").then(async ({ Store }) => (await Store.open()).event(id).body()).then(done, () => done(null))
  JS

  def self.included(base)
    base.setup { open_line }
    base.teardown { close_line }
  end

  private

  def open_line
    visit "/up"
    server = Capybara.current_session.server
    @line = CutLine.new(server.host, server.port)
    @app_host = Capybara.app_host
    Capybara.app_host = @line.url
    @downloads = Rails.root.join("tmp/no_internet_#{SecureRandom.hex(4)}").tap(&:mkpath)
    save_files_there
  end

  def close_line
    Capybara.app_host = @app_host
    @line.cut
    @downloads.rmtree
    Features.settings = nil
  end

  def save_files_there
    page.driver.browser.execute_cdp("Browser.setDownloadBehavior", behavior: "allow", downloadPath: @downloads.to_s)
  end

  def page_address = "/no-internet/##{@event.id}"

  def prepare
    sign_in_as(users(:organizer_user))
    visit page_address
    click_button "Prepare", wait: 30 # a slow machine opens the page late
    assert_text "This computer is ready.", wait: 60
  end

  def reload = page.driver.browser.navigate.refresh

  # The line is down and the page is opened again: everything comes from the computer.
  def without_internet
    page.driver.browser.logs.get(:browser)
    @line.cut
    reload
    assert_text "Round 1. 0 of 4 tables have a result.", wait: 20
    click_button "Go on without internet"
    assert_text "0 of 4 tables have a result", wait: 30
    assert_selector "[data-table]", count: 4
  end

  # The page finds the site again by itself; told, it looks at once.
  def internet_back
    @line.join
    page.execute_script("dispatchEvent(new Event('online'))")
    assert_button "Update the tournament online", wait: 20
  end

  def pick(table)
    within("[data-table='#{table}']") do
      first("li button").click
      click_button "Confirm:"
    end
  end

  def win(table)
    pick(table)
    assert_text(/Table #{table}: .+ wins\. Saved\./)
  end

  def correct(table)
    within("[data-table='#{table}']") do
      click_button "Change result"
      click_button "Draw"
      click_button "Confirm: draw"
    end
  end

  def play_round(number, close: true)
    all("[data-table]").pluck("data-table").each do |table|
      win(table) if has_selector?("[data-table='#{table}'] li button", wait: 0)
    end
    return unless close

    assert_text "Every table has a result. Close the round."
    click_button "Close round", match: :first # the one at the foot of the window too, far down the page
    assert_no_button "Close round"
    assert_text(/Round #{number + 1} is ready|Make the cut/)
  end

  def publish_and_play(number, close: true)
    click_button "Publish"
    click_button "Start"
    assert_text(/0 of \d tables have a result|The table has no result yet/)
    play_round(number, close: close)
  end

  def show_round(name)
    find(".round-menu summary").click
    within(".round-menu-panel") { click_button name }
  end

  def seats_on_screen = all("[data-table]").map { |table| [table["data-table"], table.all("li").pluck("data-name")] }

  def kept = page.evaluate_async_script(KEPT, @event.id)

  # The job queue's turn.
  def site_works = perform_enqueued_jobs(only: NoInternet::UpdateJob)

  # Nothing the page needs was missing: only the questions whether the site is there, and has a newer page, may fail.
  def assert_no_errors(moment)
    asked = %r{/no-internet/((events/\h[\h-]+|worker\.js)\b| - Failed to load resource: net::ERR_)}
    assert_empty page.driver.browser.logs.get(:browser).map(&:message).grep_v(asked), moment
  end

  def downloaded
    assert_eventually { @downloads.glob("*.json").any? }
    @downloads.glob("*.json").first
  end

  def assert_eventually
    100.times { yield ? (return assert(true)) : sleep(0.1) }
    flunk "never happened"
  end
end
