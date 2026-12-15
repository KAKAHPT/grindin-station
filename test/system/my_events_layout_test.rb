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
    assert_selector "[data-my-status=wait]", text: /Waiting list #3/i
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

  # Owner's option A (2026-12-11), brought to the C1 ticket on 2026-12-14, then made the ticket itself on 2026-12-15
  # (owner on a phone: the running card still had the old look beside the tickets): in the Grid a running event's
  # card is the event ticket, the same cover, name and share button, the same foot (organizer, city, date, players,
  # save), the table line under the name, the state a green word at the organizer's right, and its buttons in one
  # row under the foot.
  test "in the Grid a running event's card is the event ticket" do
    [false, true].each do |phone|
      phone ? use_phone_viewport : page.driver.browser.manage.window.resize_to(1440, 900)
      sign_in_as(@user) unless phone
      visit my_events_path(view: "grid")
      live = "[data-my-live='#{@running.slug}']"
      assert_selector "#{live}.lp-evr.lp-evr-c"
      within(live) do
        assert_selector ".lp-evr-cov .share-btn"
        assert_selector ".lp-evr-ovl .lp-evr-m", text: /Table \d/
        assert_selector "[data-ticket-foot] [data-ticket-city]", text: "Lisboa"
        assert_selector "[data-ticket-foot] [data-ticket-count]", text: "8/32"
        assert_selector "[data-ticket-foot] [data-my-live-state]", text: I18n.t("my_events.playing_now")
      end
      assert_live_card_is_a_ticket(live_card_look(live), phone)
    end
  end

  # Owner, 2026-12-14: in the List a running event's card is one of the new rows (pick A): cover, the state over the
  # name, the buttons stacked at the right; on a phone the cover beside the name and the buttons in one row under.
  test "in the List a running event's card is a row like the others" do
    page.driver.browser.manage.window.resize_to(1440, 900)
    sign_in_as(@user)
    visit my_events_path(view: "list")
    look = live_row_look("[data-my-live='#{@running.slug}']")
    assert_equal [200, 113], look["cover"], "the cover is 200 px wide, 16:9"
    assert look["stateOverName"], "the state sits over the name"
    assert look["stacked"], "the buttons are one under the other, at the right of the name"
    assert_in_delta look["rowWidth"], look["width"], 2, "as wide as the rows under it"
    assert_equal 0, look["sideways"]

    use_phone_viewport
    visit my_events_path(view: "list")
    look = live_row_look("[data-my-live='#{@running.slug}']")
    assert look["nameBeside"], "the name sits beside the cover"
    assert look["oneRow"], "the buttons are one row under the cover"
    assert_equal 1, look["widths"], "every button the same width"
    assert_equal 0, look["sideways"]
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
    assert_selector "[data-my-rows=upcoming] [data-my-row] .me-dt", visible: :visible, minimum: 1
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

  test "Add decklist is white, Drop is dark glass, the agenda days are glass" do
    page.driver.browser.manage.window.resize_to(1440, 900)
    sign_in_as(@user)
    style = ->(el, prop) { el.evaluate_script("getComputedStyle(this).#{prop}") }
    visit my_events_path
    assert_equal "rgb(255, 255, 255)", style.call(find("[data-my-add-decklist]"), "backgroundColor")
    # New look (owner's pick A for lists, 2026-12-12): the agenda's day boxes take the lists' glass grey.
    assert_equal "rgb(30, 34, 39)",
                 style.call(find("[data-my-staffed] .me-ag:not(.me-ag-today) .me-ag-d", match: :first),
                            "backgroundColor")
    # Drop is the dark glass of the ways out (owner, 2026-12-12; was a dark red).
    assert_equal "rgba(255, 255, 255, 0.06)",
                 style.call(find("[data-my-rows=upcoming] [data-my-drop]", match: :first), "backgroundColor")

    visit my_events_path(view: "grid")
    assert_equal "rgba(255, 255, 255, 0.06)",
                 style.call(find(".lp-evr-mine [data-my-drop]", match: :first), "backgroundColor")
    # Owner, 2026-12-14: Registered only once, the amber word in the ticket's foot.
    assert_no_selector "[data-my-panel] [data-my-registered]"
    assert_equal "rgb(245, 176, 76)", style.call(find("[data-ticket-foot] [data-registered]", match: :first), "color")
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
               const ticketCover = document.querySelector("[data-ticket-grid] .lp-evr .lp-evr-cov");
               const cover = at(".lp-evr-cov"), state = at("[data-my-live-state]"), org = at(".lp-evr-org");
               const foot = at("[data-ticket-foot]"), acts = card.querySelector(".lp-evr-live-acts");
               const buttons = [...acts.querySelectorAll("a, button")].map((b) => b.getBoundingClientRect());
               const word = card.querySelector("[data-my-live-state]");
               return { coverHigh: Math.round(cover.height),
                        ticketCoverHigh: Math.round(ticketCover.getBoundingClientRect().height),
                        stateBesideOrg: state.left >= org.right && Math.abs(state.top - org.top) < 12,
                        stateColour: getComputedStyle(word).color, stateBack: getComputedStyle(word).backgroundColor,
                        actsUnderFoot: acts.getBoundingClientRect().top >= foot.bottom - 1,
                        actsLast: Math.round(box.bottom - acts.getBoundingClientRect().bottom) <= 16,
                        oneRow: buttons.every((b) => Math.abs(b.top - buttons[0].top) < 2),
                        inside: buttons.every((b) => b.left >= box.left && b.right <= box.right),
                        widths: new Set(buttons.map((b) => Math.round(b.width))).size, count: buttons.length }; })()
    JS
  end

  def live_row_look(live) # rubocop:disable Metrics/MethodLength
    page.evaluate_script(<<~JS)
      (() => { const card = document.querySelector(#{live.to_json}), box = card.getBoundingClientRect();
               const at = (css) => card.querySelector(css).getBoundingClientRect();
               const cover = at(".me-th"), state = at(".me-chip"), name = at("h3");
               const buttons = [...card.querySelectorAll(".me-acts > a, .me-acts form > button")]
                 .map((b) => b.getBoundingClientRect());
               const row = document.querySelector("[data-my-rows] .me-rw");
               return { cover: [Math.round(cover.width), Math.round(cover.height)],
                        stateOverName: state.bottom <= name.top + 1 && state.left >= cover.right,
                        stacked: buttons.every((b, i) => i == 0 || b.top >= buttons[i - 1].bottom)
                                 && buttons.every((b) => b.left >= name.right),
                        nameBeside: name.left >= cover.right && name.top < cover.bottom,
                        oneRow: buttons.every((b) => Math.abs(b.top - buttons[0].top) < 1 && b.top >= cover.bottom),
                        widths: new Set(buttons.map((b) => Math.round(b.width))).size,
                        width: box.width, rowWidth: row ? row.getBoundingClientRect().width : box.width,
                        sideways: document.documentElement.scrollWidth - document.documentElement.clientWidth }; })()
    JS
  end

  def assert_live_card_is_a_ticket(look, phone) # rubocop:disable Metrics/AbcSize
    assert_equal look["ticketCoverHigh"], look["coverHigh"], "the tickets' cover"
    assert look["stateBesideOrg"], "the state sits at the organizer's right"
    assert_equal "rgb(74, 222, 128)", look["stateColour"], "the state is a green word"
    assert_equal "rgba(0, 0, 0, 0)", look["stateBack"], "never a pill"
    assert look["actsUnderFoot"], "the buttons come under the foot"
    assert look["actsLast"], "the buttons are the card's last row"
    assert_equal 3, look["count"], "My table, Pairings, Drop"
    assert look["oneRow"], "the buttons in one row"
    assert look["inside"], "every button inside the card"
    assert_equal 1, look["widths"], "the buttons one width" if phone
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
