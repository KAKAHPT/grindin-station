# frozen_string_literal: true

require "application_system_test_case"

# Organizer mode's dashboard (owner, 2026-12-16, compact since 2026-12-23): the events table's search, filters,
# Archived, sort, Columns and See all; the notices bar's two halves; Create; and on a phone the rows in two lines, the
# switch on its own row, nothing past the screen's edge.
class OrganizerDashboardTableTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength
  setup do
    organizer = event_organizers(:standard_organizer)
    @open = build("Évora Open", :registration_open, 2.days.from_now, organizer)
    @draft = build("Braga Draft Cup", :draft, 9.days.from_now, organizer)
    @done = build("Porto Finished", :finished, 5.days.ago, organizer)
    # The table shows five at a time: the fixtures' own events, finished long ago, never push these behind See all.
    others = Event.staffed_by(organizer.user).where.not(id: [@open, @draft, @done])
    over = { state: Tournament.states[:finished], start_time: 1.year.ago, end_time: 1.year.ago + 6.hours }
    others.update_all(over) # rubocop:disable Rails/SkipsModelValidations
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

  test "five events show; See all opens the rest, See fewer folds them, and the search looks at them all" do
    more = (3..7).map { |week| build("Cup #{week}", :registration_open, week.weeks.from_now, @open.event_organizer) }
    sign_in_as users(:organizer_user)
    visit organizer_root_path

    assert_equal [@open, @draft, *more.first(3)].map(&:id), visible_ids
    assert_selector "[data-dashboard-all] small", text: "7"
    find("[data-dashboard-all]", text: "See all").click
    assert_selector "[data-dashboard-all][aria-expanded=true]", text: "See fewer"
    assert_equal 7, visible_ids.size
    find("[data-dashboard-all]").click
    assert_selector "[data-dashboard-all][aria-expanded=false]", text: "See all"
    assert_equal 5, visible_ids.size

    find("[data-dashboard-tools] input[type=search]").fill_in(with: "cup 7")
    assert_selector row(more.last), visible: :visible
    assert_equal [more.last.id], visible_ids
    assert_no_selector "[data-dashboard-all]", visible: :visible
    find("[data-dashboard-tools] input[type=search]").fill_in(with: "")
    assert_selector "[data-dashboard-all]", visible: :visible
    assert_equal 5, visible_ids.size

    # Sorted the other way round, the five are the last ones.
    find("[data-dashboard-part=upcoming] th[data-sort=date] button").click
    assert_selector "[data-dashboard-part=upcoming] th[data-sort=date][aria-sort=descending]"
    assert_equal more.reverse.map(&:id), visible_ids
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

  test "a row's ⋯ menu has the next step first, in gold, then Manage" do
    sign_in_as users(:organizer_user)
    visit organizer_root_path

    find("#{row(@open)} [data-dashboard-row-menu] summary").click
    lines = all("#{row(@open)} .seat-menu-panel a")
    assert_equal "Close registration", lines.first.text
    assert_equal "rgb(233, 213, 140)", lines.first.evaluate_script("getComputedStyle(this).color")
    within("#{row(@open)} .seat-menu-panel") { click_on "Manage" }
    assert_current_path organizer_tournament_path(@open)
  end

  test "the state is plain words, with no dot and no blue, and every column fits at 1024 px" do
    sign_in_as users(:organizer_user)
    use_phone_viewport(width: 1024, height: 900)
    visit organizer_root_path

    state = find("#{row(@open)} .odt-state")
    assert_equal "rgb(227, 230, 234)", state.evaluate_script("getComputedStyle(this).color")
    assert_equal 0, state.evaluate_script("this.children.length")
    %w[date kind state registered].each do |column|
      assert_selector "#{row(@open)} [data-col=#{column}]", visible: :visible
    end
    inside, name = page.evaluate_script(<<~JS)
      [document.querySelector("#{row(@open)}").getBoundingClientRect().right <=
         document.querySelector("[data-dashboard-events]").getBoundingClientRect().right,
       document.querySelector("#{row(@open)} .odt-name").getBoundingClientRect().width]
    JS
    assert inside, "the row runs past the card"
    assert_operator name, :>=, 180, "no room left for the name"
    no_sideways_scroll
  end

  [[390, 844], [360, 740]].each do |width, height|
    test "on a #{width} px phone each event is two lines and nothing passes the screen's edge" do
      @open.update!(name: "Torneio de Inverno de Commander Competitivo · Edição Especial de Lisboa 2026")
      Notification.create!(user: users(:organizer_user), kind: "judge_call", subject: @open)
      sign_in_as users(:organizer_user)
      use_phone_viewport(width: width, height: height)
      visit organizer_root_path

      phone_tools_fit
      phone_blocks_fit
      name_takes_the_line
      row_sheet_fits
      create_list_fits
    end
  end

  [[1280, 900], [390, 844], [360, 740]].each do |width, height|
    test "at #{width} px the Calendar's and the Week's lines are the List's: no dot, no blue, the step behind the ⋯" do
      @open.update!(name: "Torneio de Inverno de Commander Competitivo · Edição Especial de Lisboa 2026",
                    start_time: Time.current.end_of_day - 1.hour, end_time: 1.day.from_now.end_of_day)
      sign_in_as users(:organizer_user)
      use_phone_viewport(width: width, height: height)
      visit organizer_root_path

      view_line_like_the_list("calendar")
      view_line_like_the_list("week")
      find("[data-view-panel=week] [data-upn-copy='#{@open.id}'] a[data-event-name]").click
      assert_current_path organizer_tournament_path(@open)
    end
  end

  private

  def view_line_like_the_list(view)
    find("button[data-view-pick=#{view}]").click
    line = "[data-view-panel=#{view}] [data-upn-copy='#{@open.id}']"
    line_in_two_whole_rows(line)
    no_sideways_scroll
    assert_no_selector "#{line} [data-next-step]", visible: :visible
    step_on_top(line)
  end

  def line_in_two_whole_rows(line)
    colour, height, clipped = page.evaluate_script(<<~JS)
      (() => { const row = document.querySelector("#{line}"), state = row.querySelector(".odt-state");
               return [getComputedStyle(state).color, row.getBoundingClientRect().height,
                       [state, row.querySelector(".upn-meta")].some((part) => part.scrollWidth > part.clientWidth + 1)] })()
    JS
    assert_equal "rgb(227, 230, 234)", colour
    assert_operator height, :<=, 70, "more than two lines"
    assert_not clipped, "the state or the players are cut"
  end

  # Nothing lies over the open menu: neither the next lines nor the name's own link.
  def step_on_top(line)
    find("#{line} [data-dashboard-row-menu] summary").click
    step = find("#{line} [data-next-step]", text: "Close registration")
    assert step.evaluate_script(<<~JS), "the step cannot be tapped"
      (() => { const r = this.getBoundingClientRect();
               return this.contains(document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2)) })()
    JS
    find("body").send_keys(:escape)
    assert_no_selector "#{line} [data-next-step]", visible: :visible
  end

  # The tools a phone has no room for are gone, and nothing scrolls sideways.
  def phone_tools_fit
    assert_selector row(@open), visible: :visible
    no_sideways_scroll
    ["[data-dashboard-part=upcoming] thead", "[data-dashboard-export]", "[data-dashboard-columns]",
     "[data-dashboard-notes] .odt-first"].each { |css| assert_no_selector css, visible: :visible }
  end

  # The row stays inside the card, in two lines, and the view switch takes the head's whole width.
  def phone_blocks_fit
    card, line, views, head = page.evaluate_script(<<~JS)
      [document.querySelector("[data-dashboard-events]").getBoundingClientRect().right,
       document.querySelector("#{row(@open)}").getBoundingClientRect().right,
       document.querySelector("[data-dashboard-views]").getBoundingClientRect().width,
       document.querySelector("[data-dashboard-head]").getBoundingClientRect().width]
    JS
    assert_operator line, :<=, card + 0.5, "the row runs past the card"
    assert_operator find(row(@open)).evaluate_script("this.getBoundingClientRect().height"), :<=, 76,
                    "more than two lines"
    assert_in_delta head, views, 1, "the switch takes the head's whole width"
  end

  # The name's whole line opens the event, not only its letters, and a row still behind See all is never drawn.
  def name_takes_the_line
    tall, wide, line, hidden = page.evaluate_script(<<~JS)
      (() => { const link = document.querySelector("#{row(@open)} [data-event-name]"), box = link.getBoundingClientRect();
               const other = document.querySelector("#{row(@open)}").cloneNode(true); other.dataset.over = "true";
               link.closest("tbody").append(other); const shown = getComputedStyle(other).display; other.remove();
               return [box.height, box.width, link.closest("tr").getBoundingClientRect().width, shown] })()
    JS
    assert_operator tall, :>=, 34
    assert_operator wide, :>=, line - 40
    assert_equal "none", hidden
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
