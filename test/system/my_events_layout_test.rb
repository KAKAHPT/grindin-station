# frozen_string_literal: true

require "application_system_test_case"

# Owner's pick (2026-12-08): /my-events shows the events the player plays in first (J1: running now as live cards,
# Upcoming · Past as rows by default, Grid · List, a search), then the events they run or work at as a month agenda
# (C).
class MyEventsLayoutTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength
  setup do
    @user = User.create!(name: "Kaká Teste", email_address: "kk-layout@example.com", password: "password123")
    @organizer = event_organizers(:standard_organizer)
    build_running
    build_upcoming
    build_past
    build_staffed
  end

  test "on a computer the player's events come first, as rows, then the staffed agenda" do
    page.driver.browser.manage.window.resize_to(1440, 900)
    sign_in_as(@user)
    visit my_events_path

    assert_selector "[data-my-playing] [data-my-live='#{@running.slug}']", text: /Table \d/
    assert_selector "[data-my-rows=upcoming] [data-my-row]", count: 5
    assert_selector "[data-my-status=wait]", text: "Waiting list #3"
    assert_no_selector "[data-my-rows] [data-my-status=warn]"
    assert_no_selector "[data-my-rows] [data-my-status=ok]", text: I18n.t("play.events.registered")
    assert_selector "[data-my-staffed] [data-my-month]", minimum: 2
    playing, staffed =
      %w[[data-my-playing] [data-my-staffed]].map do |css|
      find(css).evaluate_script("this.getBoundingClientRect().top")
    end
    assert_operator playing, :<, staffed

    find("[data-my-tabs] a", text: /Past|Passados/).click
    assert_selector "[data-my-rows=past] [data-my-place=win]"
    assert_selector "[data-my-rows=past] [data-my-record]", text: /\d-\d-\d/

    find("[data-view-switch] a", text: "Grid").click
    assert_selector "[data-my-playing] [data-ticket-grid] .lp-evr", count: 6
    find("[data-view-switch] a", text: "List").click
    assert_selector "[data-my-rows=past]"
  end

  # Owner's option A (2026-12-11, the old box looked "robotic"): a running event's card is a ticket: the banner across
  # the top, the state as a plain green word at its right (no dot, never on the left), the name over the banner's
  # edge, and the buttons in a grey foot under everything else.
  test "a running event's card is a ticket: banner on top, state word at the right, buttons in the foot" do
    [false, true].each do |phone|
      phone ? use_phone_viewport : page.driver.browser.manage.window.resize_to(1440, 900)
      sign_in_as(@user) unless phone
      visit my_events_path
      live = "[data-my-live='#{@running.slug}']"
      assert_selector live

      look = live_card_look(live)
      assert_live_card_is_a_ticket(look)
    end
  end

  # Owner, 2026-12-11: on a computer a lone running event filled the whole width; it is one box the size of a ticket.
  test "on a computer a running event's card is the size of a ticket, its buttons inside it" do
    page.driver.browser.manage.window.resize_to(1440, 900)
    sign_in_as(@user)
    visit my_events_path(view: "grid")
    live = "[data-my-live='#{@running.slug}']"
    assert_selector live

    card, ticket =
      [live, "[data-my-playing] [data-ticket-grid] .lp-evr"].map do |css|
      page.evaluate_script("document.querySelector(#{css.to_json}).getBoundingClientRect().width")
    end
    assert_in_delta ticket, card, 2, "the running card is as wide as a ticket"
    inside = page.evaluate_script(<<~JS)
      (() => { const c = document.querySelector(#{live.to_json}).getBoundingClientRect();
               return [...document.querySelectorAll(#{"#{live} .me-acts a, #{live} .me-acts button".to_json})]
                 .every((b) => { const r = b.getBoundingClientRect(); return r.left >= c.left && r.right <= c.right; }); })()
    JS
    assert inside, "every button sits inside the card"
  end

  test "on a phone nothing scrolls sideways and the rows keep the name and the buttons" do
    use_phone_viewport
    sign_in_as(@user)
    visit my_events_path
    assert_selector "[data-my-rows=upcoming] [data-my-row] .me-n", visible: :visible, minimum: 1
    assert_equal page.evaluate_script("document.documentElement.clientWidth"),
                 page.evaluate_script("document.documentElement.scrollWidth")
    # Owner, 2026-12-08: the buttons have one width on every row.
    widths = page.evaluate_script(<<~JS)
      [...document.querySelectorAll("[data-my-rows=upcoming] .me-acts a, [data-my-rows=upcoming] .me-acts button")]
        .map((el) => Math.round(el.getBoundingClientRect().width))
    JS
    assert_equal 1, widths.uniq.size, "button widths differ: #{widths.inspect}"
    # Owner, 2026-12-08: no coloured bar between the day and the agenda card (phones and computers).
    assert_selector "[data-my-staffed] .me-ag-c", minimum: 1
    assert_equal "none", page.evaluate_script(
      "getComputedStyle(document.querySelector('[data-my-staffed] .me-ag-c'), '::after').content"
    )
  end

  test "the search box's text and its Search hint are white, on a phone and a computer" do
    sign_in_as(@user)
    [-> { use_phone_viewport }, -> { page.driver.browser.manage.window.resize_to(1440, 900) }].each do |screen|
      screen.call
      visit my_events_path
      box = find(".me-search .field-input")
      assert_equal "rgb(255, 255, 255)", box.evaluate_script("getComputedStyle(this).color")
      assert_equal "rgb(255, 255, 255)", box.evaluate_script("getComputedStyle(this, '::placeholder').color")
    end
  end

  test "Add decklist is white, View event matches the tickets, Drop is dark glass, the agenda days are glass" do
    page.driver.browser.manage.window.resize_to(1440, 900)
    sign_in_as(@user)
    style = ->(el, prop) { el.evaluate_script("getComputedStyle(this).#{prop}") }
    visit my_events_path
    assert_equal "rgb(255, 255, 255)", style.call(find("[data-my-add-decklist]"), "backgroundColor")
    list_view = find("[data-my-rows=upcoming] .me-acts .btn-secondary", match: :first)
    # New look (owner's pick A for lists, 2026-12-12): the agenda's day boxes take the lists' glass grey.
    assert_equal "rgb(30, 34, 39)",
                 style.call(find("[data-my-staffed] .me-ag:not(.me-ag-today) .me-ag-d", match: :first),
                            "backgroundColor")
    list_bg = style.call(list_view, "backgroundColor")
    # Drop is the dark glass of the ways out (owner, 2026-12-12; was a dark red).
    assert_equal "rgba(255, 255, 255, 0.06)",
                 style.call(find("[data-my-rows=upcoming] [data-my-drop]", match: :first), "backgroundColor")

    visit my_events_path(view: "grid")
    assert_equal list_bg,
                 style.call(find(".lp-evr-stub .btn-secondary:not([data-my-drop])", match: :first), "backgroundColor")
    assert_equal "rgba(255, 255, 255, 0.06)",
                 style.call(find(".lp-evr-stub [data-my-drop]", match: :first), "backgroundColor")
    assert_equal "rgb(134, 239, 172)", style.call(find("[data-my-panel] [data-my-registered]", match: :first), "color")
    field = find("[data-my-decklist-form] .field-input", match: :first)
    # New look (owner's pick C for decklists, 2026-12-12): the ticket's deck field is dark with white letters.
    assert_equal ["rgba(255, 255, 255, 0.06)", "rgb(255, 255, 255)"],
                 [style.call(field, "backgroundColor"), style.call(field, "color")]
  end

  # Owner, 2026-12-08: the Grid · List switch on My events wears the /events switch's colours.
  test "Grid · List on My events looks like the one on Events" do
    page.driver.browser.manage.window.resize_to(1440, 900)
    sign_in_as(@user)
    look =
      lambda do
        page.evaluate_script(<<~JS)
          (() => {
            const seg = document.querySelector("[data-view-switch]:not([data-my-tabs])");
            const on = getComputedStyle(seg.querySelector(".seg-on"));
            const off = getComputedStyle(seg.querySelector("a:not(.seg-on)"));
            return [getComputedStyle(seg).backgroundColor, on.backgroundColor, on.color, off.color];
          })()
        JS
      end
    visit events_path
    events = look.call
    visit my_events_path
    assert_equal events, look.call
  end

  private

  def tournament(name, players:, state:, starts:, **attrs)
    event = TournamentBuilder.build(players: players, organizer: @organizer, state: state)
    limit = attrs.delete(:maximum_participants)
    event.update_columns(name: name, start_time: starts, end_time: starts + 10.hours, slug: name.parameterize, **attrs) # rubocop:disable Rails/SkipsModelValidations
    event.update_columns(participants_range: 2..limit) if limit # rubocop:disable Rails/SkipsModelValidations
    event.reload
  end

  def enter(event, **attrs)
    event.event_participants.create!(player: @user.player, accepted_terms: true).tap do |entry|
      entry.update_columns(**attrs) if attrs.any? # rubocop:disable Rails/SkipsModelValidations
    end
  end

  def live_card_look(live) # rubocop:disable Metrics/MethodLength
    page.evaluate_script(<<~JS)
      (() => { const card = document.querySelector(#{live.to_json}), box = card.getBoundingClientRect();
               const at = (css) => card.querySelector(css).getBoundingClientRect();
               const cover = at(".me-th"), state = at(".me-chip"), name = at("h3"), foot = at(".me-acts");
               const chip = card.querySelector(".me-chip");
               return { coverWide: Math.round(box.width - cover.width), coverTop: Math.round(cover.top - box.top),
                        stateRight: box.right - state.right, stateLeft: state.left - box.left,
                        stateOnCover: state.top >= cover.top && state.bottom <= cover.bottom,
                        dot: getComputedStyle(chip, "::before").content,
                        chipBack: getComputedStyle(chip).backgroundColor,
                        nameOverEdge: name.top < cover.bottom && name.bottom > cover.top,
                        footLast: Math.round(box.bottom - foot.bottom), footWide: Math.round(box.width - foot.width),
                        footBack: getComputedStyle(card.querySelector(".me-acts")).backgroundColor }; })()
    JS
  end

  def assert_live_card_is_a_ticket(look) # rubocop:disable Metrics/AbcSize, Metrics/MethodLength
    assert_equal 0, look["coverWide"], "the banner runs across the card"
    assert_equal 0, look["coverTop"]
    assert look["stateOnCover"], "the state sits on the banner"
    assert_operator look["stateRight"], :<=, 20, "the state is at the right"
    assert_operator look["stateLeft"], :>, look["stateRight"] * 3
    assert_equal "none", look["dot"], "no dot before the state"
    assert_equal "rgba(0, 0, 0, 0)", look["chipBack"], "the state is a plain word, never a pill"
    assert look["nameOverEdge"], "the name sits over the banner's edge"
    assert_equal 0, look["footLast"], "the buttons are the card's foot"
    assert_equal 0, look["footWide"]
    assert_equal "rgb(65, 71, 79)", look["footBack"], "the tickets' foot grey (new look, STUB A, 2026-12-12)"
  end

  def build_running
    @running = tournament("Lisbon cEDH Cup", players: 7, state: :swiss, starts: 2.hours.ago,
                                             address: "Rua Augusta 10, Lisboa", maximum_participants: 32)
    enter(@running)
    @running.rounds.create!(type: SwissRound, number: 1).update!(published: true, started_at: 10.minutes.ago)
  end

  def build_upcoming
    [["Porto Weekly #42", 11, "Porto", 7, {}],
     ["Setúbal Showdown", 15, "Setúbal", 16, { decklist: "https://moxfield.com/decks/abc" }],
     ["Coimbra Open", 23, "Coimbra", 28, { decklist: "https://moxfield.com/decks/def" }],
     ["Winter Clash", 11, "Lisboa", 42, { waitlisted: true, waitlist_position: 3 }],
     ["Braga Spring Open", 19, "Braga", 70,
      { decklist: "https://moxfield.com/decks/ghi" }]].each do |name, players, city, days, entry|
      event = tournament(name, players: players, state: :registration_open, starts: days.days.from_now,
                               address: "Centro, #{city}", maximum_participants: 32)
      enter(event, **entry)
    end
  end

  def build_past
    [["Lisbon Weekly #38", 1, 6], ["cEDH PT Nationals 2026", 3, 20], ["Autumn Clash", 9, 35], ["Coimbra Cup", 2, 50],
     ["Halloween Brawl", 12, 60], ["Gaia Night #7", 5, 80]].each do |name, place, days|
      event = tournament(name, players: 11, state: :swiss, starts: days.days.ago, address: "Centro, Lisboa",
                               swiss_rounds_count: 2, top_cut_size: 4)
      finish(event, enter(event), place)
    end
  end

  # Two swiss rounds played, the viewer's final place, the tournament finished.
  def finish(event, entry, place)
    2.times do |i|
      event.rounds.create!(type: SwissRound, number: i + 1)
      TournamentBuilder.play_round!(event, winners: [1, 2, 3].index_with { |pod| (pod + i + place) % 4 })
    end
    entry.update_columns(final_position: place) # rubocop:disable Rails/SkipsModelValidations
    event.update_column(:state, Tournament.states[:finished]) # rubocop:disable Rails/SkipsModelValidations
  end

  def build_staffed
    [["Northgate Grand Open", :swiss, 0, "organizer"], ["Gaia's Eye Cradle", :registration_open, 5, "organizer"],
     ["Weekly #42", :registration_open, 9, "judge"], ["Braga Masters", :registration_open, 12, "scorekeeper"],
     ["New Year Brawl", :registration_closed, 24, "organizer"], ["P9Q Qualifier", :registration_open, 33, "organizer"],
     ["Algarve Open", :draft, 60, "organizer"]].each do |name, state, days, role|
      event = tournament(name, players: 9, state: state, starts: days.days.from_now.change(hour: 10),
                               address: "Centro, Lisboa", maximum_participants: 48)
      EventStaff.create!(event: event, user: @user, role: role)
    end
  end
end
