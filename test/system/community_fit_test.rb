# frozen_string_literal: true

require "application_system_test_case"

# Organizer mode → Community with the longest names and full lists, on every size of screen and in the three languages:
# nothing leaves the screen and no words run into the ones beside them. On a phone the menu of everybody chosen and its
# windows are sheets.
class CommunityFitTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength
  include CommunityWorld
  include Collaborators

  TABS = %w[players champions euro metagame statistics].freeze
  WIDTHS = [360, 390, 768, 1024, 1440].freeze
  PHONES = [360, 380, 390, 412, 430].freeze
  LONG = ["Maximiliano Bartolomeu Vasconcelos de Albuquerque", "Wolfeschlegelsteinhausenbergerdorff"].freeze
  CUP = "Grande Torneio Nacional de Commander Competitivo do Algarve"
  DECKS = ["Rograkh, Son of Rohgahh / Silas Renn, Seeker Adept", "Thrasios, Triton Hero / Tymna the Weaver",
           "Kinnan, Bonder Prodigy"].freeze

  # The words on the page that leave the screen, and those that share a line's room with a neighbour's: read from the
  # letters themselves, cut where a box cuts them.
  FAULTS = <<~JS
    (() => {
      const wide = document.documentElement.clientWidth, faults = [];
      const seen = (node) => {
        const el = node.parentElement;
        if (!node.data.trim() || !el.checkVisibility({ checkVisibilityCSS: true }) || el.closest(".sr-only, option, .filter-fold-panel")) return [];
        const range = document.createRange();
        range.selectNodeContents(node);
        let [left, right] = [0, Infinity];
        for (let up = el; up && up !== document.body; up = up.parentElement) {
          if (getComputedStyle(up).overflowX === "visible") continue;
          const box = up.getBoundingClientRect();
          left = Math.max(left, box.left); right = Math.min(right, box.right);
        }
        return [...range.getClientRects()].map((r) => ({ l: Math.max(r.left, left), r: Math.min(r.right, right), t: r.top, b: r.bottom }));
      };
      const words = (root) => {
        const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT), found = [];
        while (walker.nextNode()) found.push(...seen(walker.currentNode));
        return found;
      };
      const page = document.querySelector("[data-community]");
      words(page).filter((w) => w.r > wide + 1 || w.l < 0).forEach(() => faults.push("off the screen"));
      page.querySelectorAll("tr, .cm-strip, .cm-figures, .cm-lands, .cm-tabs, .cm-h, .cm-tools, .cm-head, .cm-months, .cm-lines li").forEach((line) => {
        const parts = [...line.children].map(words);
        parts.forEach((one, i) => parts.slice(i + 1).forEach((two) => one.forEach((a) => two.forEach((b) => {
          if (Math.min(a.r, b.r) - Math.max(a.l, b.l) > 1 && Math.min(a.b, b.b) - Math.max(a.t, b.t) > 5) faults.push("over one another: " + line.innerText.replace(/\\s+/g, " ").slice(0, 80));
        }))));
      });
      if (document.documentElement.scrollWidth > wide) faults.push("the page slides sideways");
      return [...new Set(faults)];
    })()
  JS

  setup do
    @organizer = other_organizer
    fill_the_community
    sign_in_as @organizer.user
  end

  teardown { page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride") }

  %w[en pt es].each do |locale|
    test "every tab fits every screen in #{locale}" do
      TABS.each do |tab|
        use_phone_viewport(width: WIDTHS.first)
        visit organizer_community_path(tab: tab, locale: locale, months: 24)
        assert_selector "[data-community-tab-panel=#{tab}]"
        WIDTHS.each do |width|
          use_phone_viewport(width: width, height: 900)
          assert_empty page.evaluate_script(FAULTS), "#{tab} at #{width} px"
        end
      end
    end
  end

  test "on a phone the search has room for a long name, whatever country is chosen" do
    %w[en pt es].each do |locale|
      PHONES.each do |width|
        use_phone_viewport(width: width, height: 844)
        visit organizer_community_path(locale: locale, country: "GB", q: "Maximiliano Bartolomeu")
        cut = page.evaluate_script(<<~JS)
          (() => { const box = document.querySelector(".cm-filters input[type=search]"); return box.scrollWidth - box.clientWidth; })()
        JS
        assert_operator cut, :<=, 0, "#{width} px in #{locale}"
      end
    end
  end

  test "on a phone everybody chosen is invited and written to from sheets at the foot of the screen" do
    use_phone_viewport(width: 360, height: 780)
    visit organizer_community_path(locale: "pt")
    all("input.cm-tick").first(3).each(&:click)
    choose_from_actions { click_button "Convidar para um evento" }
    within("[data-community-menu=chosen]") { click_button CUP }
    assert_sheet "Convidar 3 jogadores"
    click_button "Enviar 3 convites"
    assert_selector "#notices", text: "3 convites enviados."
    assert_equal 3, @event.event_invitations.count

    all("input.cm-tick").first(2).each(&:click)
    choose_from_actions { click_button "Enviar mensagem" }
    assert_sheet "Mensagem para 2 jogadores"
    # Under 16 px an iPhone enlarges the page when the field is tapped.
    assert_equal "16px", page.evaluate_script("getComputedStyle(document.querySelector('#modal textarea')).fontSize")
    fill_in "Mensagem", with: "Até segunda!"
    click_button "Enviar mensagem"
    assert_selector "#notices", text: "Mensagem enviada a 2 jogadores."
  end

  test "a player who turns it off in the account is left out of both windows" do
    using_session("player") do
      sign_in_as @players.first.user
      visit account_path(section: "visibility")
      find("input.switch[name='user[organizer_messages]']").click
      find("[data-account-save] [type=submit]").click
      assert_selector "#notices"
      assert_selector "input.switch[name='user[organizer_messages]']:not(:checked)"
    end

    visit organizer_community_path(q: LONG.first)
    find("tr[data-community-player] summary").click
    click_button "Send a message"
    assert_selector "[data-community-left-out=not_taking]"
    assert_no_selector "#modal textarea"
  end

  private

  # Long names, countries and tournaments, a player with neither country nor Elo, Euro tickets held and to choose.
  def fill_the_community
    @players =
      Array.new(30) do |i|
        known = { elo: 1450 + (i * 9), country: [nil, "GB", "NL", "PT"][i % 4] } unless i == 4
        community_player(LONG[i] || "Player #{i}", handle: "fit-#{i}", visibility: "public", **known.to_h)
      end
    draw_the_commanders
    7.times { |i| cup(i) }
    @event = open_event(CUP, invitation_only: true)
  end

  def cup(index) # rubocop:disable Metrics/AbcSize
    day = (index * 25).days.ago.to_date
    field = @players.rotate(index % 2).first(30 - (index * 4))
    event = played(field, on: day.iso8601, registered: day - 9.days, name: index.even? ? CUP : "Cup #{index}",
                          road_ticket_count: (1 if index < 3))
    event.event_participants.zip(DECKS.cycle) { |entry, deck| entry.update!(commander: deck) }
    give_the_ticket(event) if index == 1
  end

  def give_the_ticket(event)
    winner = event.event_participants.order(:final_position).first
    event.road_tickets.create!(number: 1, event_participant: winner, given_by: @organizer.user)
  end

  # The site's own pictures, so the browser asks nobody else for them.
  def draw_the_commanders
    art = ActionController::Base.helpers.asset_path("landing/c1.jpg")
    DECKS.each do |name|
      cards = name.split(" / ")
      CommanderArt.create!(name_key: CommanderArt.key_for(name), card_names: cards, artists: cards.map { "A" },
                           art_urls: cards.map { art }, colors: %w[U], looked_up_at: Time.current)
    end
  end

  def choose_from_actions(&block)
    find("[data-community-menu=chosen] > summary").click
    within("[data-community-menu=chosen]", &block)
  end

  # From one side of the screen to the other, down to its foot.
  def assert_sheet(title)
    assert_selector "#modal h3", text: title
    box = find("[data-modal-card]").rect
    assert_equal [0, 360, 780], [box.x, box.width, box.y + box.height].map(&:round)
  end
end
