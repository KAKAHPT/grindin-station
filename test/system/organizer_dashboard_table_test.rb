# frozen_string_literal: true

require "application_system_test_case"

# Organizer mode's dashboard, owner's option A of the TopDeck-like panel (2026-12-16): the events table's search,
# filters, Archived, sort and Columns; the notices bar's two halves; Create; and on a phone the rows as short blocks,
# the switch on its own row, nothing past the screen's edge.
class OrganizerDashboardTableTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength
  setup do
    organizer = event_organizers(:standard_organizer)
    @open = build("Évora Open", :registration_open, 2.days.from_now, organizer)
    @draft = build("Braga Draft Cup", :draft, 9.days.from_now, organizer)
    @done = build("Porto Finished", :finished, 5.days.ago, organizer)
  end

  def build(name, state, start, organizer)
    event = TournamentBuilder.build(players: 4, organizer: organizer, state: state)
    event.update_columns(name: name, start_time: start, end_time: start + 6.hours) # rubocop:disable Rails/SkipsModelValidations
    event
  end

  def row(event) = "tr[data-event='#{event.id}']"

  def visible_ids = all("[data-dashboard-part=upcoming] tr[data-event]", visible: :visible).pluck("data-event")

  def no_sideways_scroll
    assert_equal page.evaluate_script("document.documentElement.clientWidth"),
                 page.evaluate_script("document.documentElement.scrollWidth"), "the page scrolls sideways"
  end

  test "the search finds a name with or without accents and says when nothing matches" do
    sign_in_as users(:organizer_user)
    visit organizer_root_path

    find("[data-dashboard-tools] input[type=search]").fill_in(with: "evora")
    assert_selector row(@open), visible: :visible
    assert_no_selector row(@draft), visible: :visible

    find("[data-dashboard-tools] input[type=search]").fill_in(with: "zzz nothing")
    assert_selector "[data-dashboard-part=upcoming] [data-dashboard-no-match]", visible: :visible
    find("[data-dashboard-tools] input[type=search]").fill_in(with: "")
    assert_selector row(@draft), visible: :visible
  end

  test "State narrows the table and its chip names the pick; All brings everything back" do
    sign_in_as users(:organizer_user)
    visit organizer_root_path

    find("[data-dashboard-filter=state] summary").click
    find("[data-dashboard-filter=state] button[data-filter-value=draft]").click

    assert_selector "[data-dashboard-filter=state] summary[data-active]", text: "Draft"
    assert_no_selector "[data-dashboard-filter=state] .odt-menu-panel", visible: :visible
    assert(visible_ids.all? { |id| Event.find(id).state == "draft" }, "only drafts show")
    assert_includes visible_ids, @draft.id

    find("[data-dashboard-filter=state] summary").click
    find("[data-dashboard-filter=state] button[data-filter-value='']").click
    assert_selector "[data-dashboard-filter=state] summary:not([data-active])", text: "State"
    assert_selector row(@open), visible: :visible
  end

  test "Archived swaps in the finished events, hides State and Date, and turns back" do
    sign_in_as users(:organizer_user)
    visit organizer_root_path
    assert_no_selector row(@done), visible: :visible

    find("[data-dashboard-archive]").click

    assert_selector "[data-dashboard-archive][aria-pressed=true]"
    assert_selector row(@done), visible: :visible
    assert_no_selector row(@open), visible: :visible
    assert_no_selector "[data-dashboard-filter=state]", visible: :visible
    assert_no_selector "[data-dashboard-filter=date]", visible: :visible
    assert_selector "[data-dashboard-filter=kind]", visible: :visible

    find("[data-dashboard-part=archived] .odt-arch-note button").click
    assert_selector row(@open), visible: :visible
    assert_selector "[data-dashboard-filter=state]", visible: :visible
  end

  test "a column's head sorts the table, and Columns hides a column on this device" do
    sign_in_as users(:organizer_user)
    visit organizer_root_path

    find("[data-dashboard-part=upcoming] th[data-sort=name] button").click
    names = all("[data-dashboard-part=upcoming] tr[data-event] [data-event-name] b").map(&:text)
    assert_equal names.sort_by { |name| I18n.transliterate(name).downcase }, names
    assert_selector "[data-dashboard-part=upcoming] th[data-sort=name][aria-sort=ascending]"

    find("[data-dashboard-columns] summary").click
    find("[data-dashboard-columns] input[data-column=registered]").uncheck
    assert_no_selector "[data-dashboard-part=upcoming] td[data-col=registered]", visible: :visible

    visit organizer_root_path
    assert_no_selector "[data-dashboard-part=upcoming] td[data-col=registered]", visible: :visible
    find("[data-dashboard-columns] summary").click
    find("[data-dashboard-columns] input[data-column=registered]").check
    assert_selector "[data-dashboard-part=upcoming] td[data-col=registered]", visible: :visible
  end

  test "Calendar hides the table's tools; List brings them back" do
    sign_in_as users(:organizer_user)
    visit organizer_root_path

    find("button[data-view-pick=calendar]").click
    assert_selector "[data-view-panel=calendar]", visible: :visible
    assert_no_selector "[data-dashboard-tools]", visible: :visible

    find("button[data-view-pick=list]").click
    assert_selector "[data-dashboard-tools]", visible: :visible
    assert_selector row(@open), visible: :visible
  end

  test "the notices bar opens one half at a time, and Dismiss all empties and hides its half" do
    Notification.create!(user: users(:organizer_user), kind: "judge_call", subject: @open)
    sign_in_as users(:organizer_user)
    visit organizer_root_path
    assert_no_selector "[data-notes-list]", visible: :visible

    find_by_id("dashboard_need_you").click
    assert_selector "[data-notes-list=needs] [data-alert]", visible: :visible
    assert_selector "#dashboard_need_you[aria-expanded=true]"

    find_by_id("dashboard_happened_half").click
    assert_no_selector "[data-notes-list=needs]", visible: :visible
    assert_selector "[data-notes-list=happened] [data-act-group]", visible: :visible

    within("[data-notes-list=happened]") { find("button[data-act-dismiss-all=happened]").click }
    assert_selector "#dashboard_happened_half[data-empty]", visible: :all
    assert_no_selector "#dashboard_happened_half", visible: :visible
    assert_no_selector "[data-notes-list=happened]", visible: :visible
    assert_selector "#dashboard_need_you", visible: :visible
  end

  test "Create opens its kinds and leads to a new tournament" do
    sign_in_as users(:organizer_user)
    visit organizer_root_path

    find("[data-dashboard-create] summary").click
    assert_selector "[data-dashboard-create] a[data-create-kind]", count: 3, visible: :visible
    find("[data-dashboard-create] a[data-create-kind=tournaments]").click
    assert_current_path new_organizer_tournament_path
  end

  test "a row's ⋯ menu opens Manage" do
    sign_in_as users(:organizer_user)
    visit organizer_root_path

    find("#{row(@open)} [data-dashboard-row-menu] summary").click
    within("#{row(@open)} .seat-menu-panel") { click_on "Manage" }
    assert_current_path organizer_tournament_path(@open)
  end

  test "between 1024 and 1279 px Type and Next step fold into the row, and Columns hides those copies too" do
    sign_in_as users(:organizer_user)
    use_phone_viewport(width: 1100, height: 900)
    visit organizer_root_path

    assert_no_selector "[data-dashboard-part=upcoming] th[data-col=next]", visible: :visible
    assert_selector "#{row(@open)} .odt-name-kind", visible: :visible
    assert_selector "#{row(@open)} .odt-st-next", visible: :visible

    find("[data-dashboard-columns] summary").click
    %w[kind next].each { |column| find("[data-dashboard-columns] input[data-column=#{column}]").uncheck }
    assert_no_selector "#{row(@open)} .odt-name-kind", visible: :visible
    assert_no_selector "#{row(@open)} .odt-st-next", visible: :visible
    %w[kind next].each { |column| find("[data-dashboard-columns] input[data-column=#{column}]").check }
  end

  [[390, 844], [360, 740]].each do |width, height|
    test "on a #{width} px phone each event is a short block and nothing passes the screen's edge" do
      @open.update!(name: "Torneio de Inverno de Commander Competitivo · Edição Especial de Lisboa 2026")
      Notification.create!(user: users(:organizer_user), kind: "judge_call", subject: @open)
      sign_in_as users(:organizer_user)
      use_phone_viewport(width: width, height: height)
      visit organizer_root_path

      phone_tools_fit
      phone_blocks_fit
      row_sheet_fits
      create_list_fits
    end
  end

  private

  # The tools a phone has no room for are gone, and nothing scrolls sideways.
  def phone_tools_fit
    assert_selector row(@open), visible: :visible
    no_sideways_scroll
    ["[data-dashboard-part=upcoming] thead", "[data-dashboard-export]", "[data-dashboard-columns]",
     "[data-dashboard-notes] .odt-first"].each { |css| assert_no_selector css, visible: :visible }
  end

  # The row stays inside the card, and the view switch takes the head's whole width.
  def phone_blocks_fit
    card, line, views, head = page.evaluate_script(<<~JS)
      [document.querySelector("[data-dashboard-events]").getBoundingClientRect().right,
       document.querySelector("#{row(@open)}").getBoundingClientRect().right,
       document.querySelector("[data-dashboard-views]").getBoundingClientRect().width,
       document.querySelector("[data-dashboard-head]").getBoundingClientRect().width]
    JS
    assert_operator line, :<=, card + 0.5, "the row runs past the card"
    assert_in_delta head, views, 1, "the switch takes the head's whole width"
  end

  # A row's ⋯ opens as a sheet that sits on the screen.
  def row_sheet_fits
    find("#{row(@open)} [data-dashboard-row-menu] summary").click
    left, right, bottom, wide, tall = page.evaluate_script(<<~JS)
      (() => { const r = document.querySelector("#{row(@open)} .seat-menu-panel").getBoundingClientRect();
               return [r.left, r.right, r.bottom, window.innerWidth, window.innerHeight] })()
    JS
    assert_operator left, :>=, 0
    assert_operator right, :<=, wide + 0.5
    assert_operator bottom, :<=, tall + 0.5, "the sheet sits on the screen"
    find("body").send_keys(:escape)
  end

  # Create's list starts and ends on the screen, and the page still does not scroll sideways.
  def create_list_fits
    find("[data-dashboard-create] summary").click
    left, right, wide = page.evaluate_script(<<~JS)
      (() => { const r = document.querySelector("[data-dashboard-create] .hero-menu-panel").getBoundingClientRect();
               return [r.left, r.right, document.documentElement.clientWidth] })()
    JS
    assert_operator left, :>=, 0, "Create's list starts on the screen"
    assert_operator right, :<=, wide, "Create's list ends on the screen"
    no_sideways_scroll
  end
end
