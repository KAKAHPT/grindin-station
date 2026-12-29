# frozen_string_literal: true

require "application_system_test_case"

# My events on a phone: ten events took seven screens as tickets. One short line each, whole names, the line opening the
# event; the computer keeps its tickets and rows.
class MyEventsAgendaPhoneTest < ApplicationSystemTestCase
  NAMES = ["Porto Weekly", "Setúbal Showdown", "Coimbra Open Winter Championship of the North 2027", "Winter Clash",
           "Braga Spring Open", "Aveiro Pods Night", "Algarve Cup", "Minho Cup", "Lisboa Open"].freeze

  setup do
    @organizer = event_organizers(:standard_organizer)
    @user = User.create!(name: "Agenda Phone", email_address: "agenda-phone@example.com", password: "password123")
    @events = NAMES.each_with_index.map { |name, i| event(name, (i + 2).days.from_now.change(hour: 10)) }
    sign_in_as(@user)
  end

  test "nine events fit in a screen and a half, names whole, nothing off the screen, in the three languages" do
    [390, 360].product(%w[en pt es]).each do |width, locale|
      use_phone_viewport(width: width, height: 844)
      visit my_events_path(locale: locale)
      assert_selector "[data-agenda-row]", count: 9
      assert_no_selector "[data-my-row], [data-upcoming-event], .me-tools [data-view-switch]"
      look = page.evaluate_script(<<~JS)
        (() => { const rows = [...document.querySelectorAll("[data-agenda-row]")], box = (el) => el.getBoundingClientRect();
                 const name = (row) => row.querySelector("h3"), end = (row) => row.lastElementChild;
                 return { screens: (box(rows.at(-1)).bottom + scrollY) / innerHeight,
                          cut: rows.filter((r) => name(r).scrollWidth > name(r).clientWidth + 1).length,
                          over: rows.filter((r) => box(name(r)).right > box(end(r)).left + 1 || box(end(r)).right > innerWidth - 15).length,
                          low: rows.filter((r) => box(r).height < 60).length,
                          sideways: document.documentElement.scrollWidth - innerWidth }; })()
      JS
      assert_operator look.delete("screens"), :<=, 1.5, "#{width} #{locale}"
      assert_equal({ "cut" => 0, "over" => 0, "low" => 0, "sideways" => 0 }, look, "#{width} #{locale}")
    end
  end

  test "a line opens the event from anywhere, and Add decklist its deck" do
    use_phone_viewport
    visit my_events_path
    row = find("[data-agenda-row='#{@events.first.slug}']")
    [[0.03, 0.5], [0.5, 0.15], [0.5, 0.9]].each do |x, y|
      assert_equal play_event_path(@events.first.slug), row.evaluate_script(<<~JS)
        ((r) => new URL(document.elementFromPoint(r.left + r.width * #{x}, r.top + r.height * #{y}).closest("a").href).pathname)(this.getBoundingClientRect())
      JS
    end
    row.find("[data-agenda-todo]").click
    assert_current_path play_event_path(@events.first.slug)
    assert_selector "#you"
  end

  test "a running event stands on top with My table and Drop" do
    running = event("Lisbon Cup", 1.hour.ago, state: :swiss)
    running.rounds.create!(type: SwissRound, number: 1).update!(published: true, started_at: 1.minute.ago)
    use_phone_viewport
    visit my_events_path
    within "[data-agenda-live='#{running.slug}']" do
      assert_text "Playing now"
      assert_text(/Table \d/)
      assert_link "My table", href: play_me_path(running.slug)
      find("[data-my-drop]").click
      assert_selector "dialog[open]"
    end
  end

  test "a saved event's bookmark is pressed in its line" do
    saved = event("Saved Open", 20.days.from_now, enrol: false)
    SavedEvent.create!(user: @user, event: saved)
    use_phone_viewport
    visit my_events_path(show: "saved")
    find("[data-agenda-row='#{saved.slug}'] .save-btn").click
    assert_selector "[data-agenda-row='#{saved.slug}'] .save-btn[aria-pressed=false]"
    assert_no_selector "[data-agenda-row] .save-words", visible: :visible
    assert_not SavedEvent.exists?(user: @user, event: saved)
  end

  test "Share hands the list to the phone, and copies it where there is no share sheet" do
    use_phone_viewport
    visit my_events_path
    page.execute_script(<<~JS)
      Object.defineProperty(navigator, "share", { value: async (d) => { window.__shared = d.text }, configurable: true });
    JS
    find("[data-agenda-share]").click
    assert_includes page.evaluate_script("window.__shared"), play_event_path(@events.last.slug)

    page.execute_script(<<~JS)
      Object.defineProperty(navigator, "share", { value: undefined, configurable: true });
      Object.defineProperty(navigator, "clipboard", { value: { writeText: async (t) => { window.__copied = t } }, configurable: true });
    JS
    find("[data-agenda-share]").click
    assert_selector "[data-agenda-share][data-copied]"
    assert_includes page.evaluate_script("window.__copied"), "Porto Weekly"
  end

  test "a computer keeps its rows and has no phone list" do
    page.driver.browser.manage.window.resize_to(1440, 900)
    visit my_events_path(view: "list")
    assert_selector "[data-my-row]", count: 9
    assert_no_selector "[data-agenda-row], [data-agenda-share], [data-agenda-running]"
  end

  private

  def event(name, start, state: :registration_open, enrol: true)
    TournamentBuilder.build(players: 3, organizer: @organizer, state: :registration_open).tap do |event|
      event.update!(name: name, start_time: start, end_time: start + 8.hours, address: "Centro, Lisboa")
      Registrations::Enroll.call(event: event, player: @user.player) if enrol
      event.update_column(:state, Tournament.states.fetch(state.to_s)) unless state == :registration_open # rubocop:disable Rails/SkipsModelValidations
    end
  end
end
