# frozen_string_literal: true

require "application_system_test_case"

# How the profile is drawn (2026-12-27): the banner from side to side right under the top bar, the name on it and
# clear of the switch, the figures in one row, nothing past the screen, on computers, tablets and phones, for the
# player and the judge, in the three languages; the grey light enough to read and Follow white.
class ProfileLookTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength
  include ProfilePeople

  SIZES = [[nil, :en], [[1024, 768], :pt], [[768, 1024], :es], [[640, 360], :en],
           [[390, 844], :pt], [[360, 780], :es], [[320, 700], :pt]].freeze
  LOOK = <<~JS
    (() => {
      const box = (el) => el.getBoundingClientRect(), q = (s) => document.querySelector(s);
      const seen = (el) => el.checkVisibility() && box(el).width > 0;
      const width = document.documentElement.clientWidth, cover = q(".pp-cover"), pill = q(".pp-switch");
      const inside = [...document.querySelectorAll(".pp-in *")].filter(seen);
      const apart = (a, b) => a.right <= b.left || b.right <= a.left || a.bottom <= b.top || b.bottom <= a.top;
      const wide = innerWidth >= 1024, months = q(".pp-months"), list = q(".pp-list");
      return {
        out: inside.filter((el) => box(el).right > width - 8 || box(el).left < 8).map((el) => el.className || el.tagName),
        cover: !cover || [box(cover).left, Math.round(box(cover).right) - width, Math.round(box(cover).top - box(q("[data-topbar]")).bottom)],
        clear: !pill || [...document.querySelectorAll("h1, .pp-who, .pp-avatar")].every((el) => apart(box(el), box(pill))),
        figures: new Set([...document.querySelectorAll(".pp-figs > div")].map((el) => Math.round(box(el).top))).size,
        room: apart(box(q(".pp-figs > div:last-child")), box(q("[data-follow]"))),
        beside: !months || (wide ? box(months).left >= box(list).right : box(months).bottom <= box(list).top),
        follow: [getComputedStyle(q("[data-follow]")).backgroundColor, Math.round(box(q("[data-follow]")).height)],
        boxes: [...document.querySelectorAll(".pp-in section, .pp-head, .pp-facts, .pp-rows > li")]
          .filter((el) => getComputedStyle(el).backgroundColor !== "rgba(0, 0, 0, 0)" || getComputedStyle(el).boxShadow !== "none").length
      };
    })()
  JS

  FIGURES = <<~JS
    (() => {
      const box = (el) => el.getBoundingClientRect(), middle = (el) => (box(el).left + box(el).right) / 2;
      const text = (el) => { const r = document.createRange(); r.selectNodeContents(el); return r; };
      const all = [...document.querySelectorAll(".pp-figs > div:not([hidden])")];
      const facts = document.querySelector(".pp-facts"), marks = [...document.querySelectorAll(".pp-marks li")];
      marks.forEach((el) => { el.hidden = false; });
      const line = document.querySelector("[data-figure=events] .pp-line");
      return {
        off: Math.max(...all.flatMap((el) => [...el.children].map((part) => Math.abs(middle(text(part)) - middle(el))))),
        under: box(line).top >= box(line.previousElementSibling).bottom,
        touch: all.some((el, i) => i && box(text(all[i - 1].children[1])).right + 4 > box(text(el.children[1])).left),
        rows: new Set(marks.map((el) => Math.round(box(el).top))).size,
        edges: [box(marks[0]).left - box(facts).left, box(facts).right - box(marks.at(-1)).right].map(Math.round),
        corner: getComputedStyle(marks[0]).borderRadius
      };
    })()
  JS

  setup do
    judge = { judge_since: 1.year.ago, judge_kind: "community", judge_languages: "Português, English",
              judge_public: true, judge_available: true }
    @user = profile_person("Maximiliana Vasconcelos-Albuquerque", country: "PT", team: "Porto Grinders",
                                                                  bio: "Sculpting the cEDH Community",
                                                                  pronouns: "she_her", **judge)
    @user.update!(organizes_as: event_organizers(:standard_organizer))
    8.times do |i|
      profile_event(@user, "O Grande Torneio de Outono de Vila Nova #{i}", Date.new(2026, 12 - i, 5),
                    position: i + 1, commander: "Kraum, Ludevic's Opus / Tymna the Weaver")
    end
    judged_event(@user, "Campeonato Nacional de Inverno por Equipas", Date.new(2026, 11, 3), head: true)
  end

  [["player", true], ["player", false], ["judge", true], ["judge", false]].each do |view, banner|
    test "the #{view} view #{'with a banner ' if banner}keeps inside the screen, the head clear, no boxes" do
      attach_banner(@user) if banner
      SIZES.each { |size, locale| assert_look(size, locale, view, banner) }
    end
  end

  # Seen on staging, 2026-12-27: in Portuguese the period fell under the title, and one's own page, with no Follow, kept
  # that button's gap before the counts.
  test "one's own page: the months' title and period on one line, the counts on the page's edge" do
    sign_in_as(@user)
    [[nil, :en], [nil, :pt], [nil, :es], [[390, 844], :pt]].each do |size, locale|
      use_phone_viewport(width: size[0], height: size[1]) if size
      visit profile_path(@user.handle, view: ("judge" if locale == :es), locale: locale)
      assert_selector "[data-follow-counts]"
      assert_equal [true, true], page.evaluate_script(<<~JS), "#{size&.first || 'computer'} px, #{locale}"
        (() => {
          const box = (s) => document.querySelector(s).getBoundingClientRect();
          const title = box("[data-months-title]"), period = box(".pp-months select"), counts = box("[data-follow-counts]");
          return [period.top < title.bottom && period.left > title.right,
                  innerWidth >= 1024 || Math.abs(counts.left - box(".pp-figs").left) < 1];
        })()
      JS
    end
  end

  # Each figure stands in the middle of its column, the games under the events; the marks look like Follow and, on a
  # phone, go from edge to edge.
  test "the figures are centred and the marks go from edge to edge on a phone" do
    [[1280, 900], [390, 844], [360, 780]].product(%i[en pt es]).each do |size, locale|
      use_phone_viewport(width: size[0], height: size[1])
      visit profile_path(@user.handle, locale: locale)
      assert_selector ".pp-marks li"
      seen = page.evaluate_script(FIGURES)
      where = "#{size.first} px, #{locale}"
      assert_operator seen["off"], :<=, 1, where
      assert seen["under"], where
      assert_not seen["touch"], where
      assert_equal [1, "8px"], seen.values_at("rows", "corner"), where
      assert_equal [0, 0], seen["edges"], where if size.first < 640
    end
  end

  test "the marks stay on one row of a phone with counts of two digits, and the judge's line keeps one size" do
    [[390, :pt], [375, :pt], [375, :es], [360, :es], [320, :pt]].each do |width, locale|
      use_phone_viewport(width: width, height: 780)
      visit profile_path(@user.handle, locale: locale)
      assert_selector ".pp-marks li"
      rows = page.evaluate_script(<<~JS)
        (() => {
          const marks = [...document.querySelectorAll(".pp-marks li")];
          marks.forEach((mark, i) => { mark.hidden = false; mark.querySelector("b").textContent = [12, 18, 25][i]; });
          const seen = marks.map((mark) => mark.getBoundingClientRect());
          return [new Set(seen.map((r) => Math.round(r.top))).size, Math.max(...seen.map((r) => r.right)) <= innerWidth - 15];
        })()
      JS
      assert_equal [1, true], rows, "#{width} px, #{locale}"
    end

    visit profile_path(@user.handle, view: "judge")
    page.execute_script(<<~JS)
      document.querySelector(".pp-figs").insertAdjacentHTML("afterend", "<p class='pp-line' data-tried>a <b>1</b></p>");
    JS
    assert_equal %w[14px 14px], page.evaluate_script(<<~JS)
      ["[data-tried]", "[data-tried] b"].map((s) => getComputedStyle(document.querySelector(s)).fontSize)
    JS
  end

  test "a month of many events shows every one of them, in the view of two years too" do
    visit profile_path(@user.handle)
    find(".pp-months select").select("2 years")
    assert page.evaluate_script(<<~JS), "each part inside its month"
      (() => {
        const month = document.querySelector(".pp-bar i").parentElement, part = month.querySelector("i");
        while (month.children.length < 12) month.append(part.cloneNode());
        const end = month.getBoundingClientRect().right;
        return [...month.children].every((one) => one.getBoundingClientRect().right <= end + 0.5);
      })()
    JS
  end

  private

  def assert_look(size, locale, view, banner)
    use_phone_viewport(width: size[0], height: size[1]) if size
    visit profile_path(@user.handle, view: (view if view == "judge"), locale: locale)
    assert_selector ".pp-figs"
    expected = { "out" => [], "cover" => (banner ? [0, 0, 0] : true), "clear" => true, "figures" => 1,
                 "room" => true, "beside" => true, "follow" => ["rgba(255, 255, 255, 0.08)", 36], "boxes" => 0 }

    assert_equal expected, page.evaluate_script(LOOK), "#{size&.first || 'computer'} px, #{locale}"
  end
end
