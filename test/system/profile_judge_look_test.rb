# frozen_string_literal: true

require "application_system_test_case"

# The judge view in the player profile's new look (owner on staging, 2026-12-16: "adapt it to the new layout, the
# structure and the colours"): the figures in the head card with no boxes, the months, the record's chips and the
# penalties floating under the card, the events as glass cards; on phones too, nothing past the card or the screen.
class ProfileJudgeLookTest < ApplicationSystemTestCase
  setup do
    @judge = User.create!(name: "Rui Juiz", handle: "rui-juiz", email_address: "rui-juiz@example.com",
                          password: "password123", country: "PT", visibility: "public", judge_since: 1.year.ago,
                          judge_kind: "community", judge_country: "PT", judge_languages: "Português, English",
                          judge_available: true, judge_verified_at: Time.zone.local(2026, 11, 2), judge_public: true)
    @judge.banner.attach(io: file_fixture("cover2.jpg").open, filename: "b.jpg", content_type: "image/jpeg")
    organizer = event_organizers(:standard_organizer)
    2.times do |i|
      event = TournamentBuilder.build(players: 4, organizer: organizer, state: :finished)
      EventStaff.create!(event: event, user: @judge, role: "judge").tap { |row| row.mark_head_judge!(true) if i.zero? }
      opened = event.start_time + 1.hour
      JudgeCall.create!(event: event, reason: "Rule", status: "closed", acknowledged_by: @judge,
                        acknowledged_at: opened, closed_at: opened + 3348)
    end
  end

  test "on a computer the figures sit in the head card and the rest floats under it" do
    visit profile_path("rui-juiz", view: "judge")
    look = read_look
    assert look["statsInCard"], "events, head judge, calls and rulings in the head card"
    assert look["labelsBeside"], "each figure's label beside its number"
    assert look["insideCard"], "every figure inside the card (#{look['overflow']})"
    assert look["rulingsInCard"], "the three ruling times in the head card"
    assert_operator look["floatTop"], :>, look["cardBottom"], "the months and penalties float under the card"
    assert look["sideBySide"], "the months beside the penalties"
    assert_equal "rgba(0, 0, 0, 0)", look["floatGround"], "the band has no box of its own"
    assert look["glassRows"], "each event is a glass card"
    assert look["headLit"], "a head judge event is lit in gold from the left"
    assert_not look["sideways"], "no sideways scroll"
    assert_equal [16], look["monthWidths"], "every month keeps its three empty squares, with an event or not"
    assert_not look["typeMark"], "no symbol before the judge's type (owner: the gavel did not read)"
    assert_operator look["recordWidth"], :>=, look["bandWidth"] - 4, "the record's chips take the band's whole width"
    assert_operator look["recordTop"], :>=, look["pensBottom"], "the chips under the months and the penalties"
  end

  [[390, 844], [360, 780]].each do |width, height|
    test "on a #{width} px phone the figures go two by two and the band is one column" do
      use_phone_viewport(width: width, height: height)
      visit profile_path("rui-juiz", view: "judge")
      look = read_look
      assert look["statsInCard"]
      assert look["twoByTwo"], "the figures two by two"
      assert look["insideCard"], "every figure inside the card (#{look['overflow']})"
      assert_not look["sideBySide"], "the penalties under the months"
      assert look["glassRows"]
      assert_not look["sideways"], "no sideways scroll"
    end
  end

  # What the tests read off the page, in one pass.
  LOOK = <<~JS
    (() => {
      const q = (s) => document.querySelector(s), box = (el) => el.getBoundingClientRect();
      const card = box(q(".pf-card")), stats = [...document.querySelectorAll("[data-judge-band] > div")];
      const figures = [...document.querySelectorAll(".pf-card [data-judge-band] > div, .pf-card [data-judge-tile], .pf-card [data-judge-type]")];
      const out = figures.filter((el) => box(el).right > card.right - 8 || box(el).left < card.left + 8);
      const months = box(q("[data-judge-months-box]")), pens = box(q("[data-judge-penalties]"));
      const head = q("tr[data-judge-event][data-head=true] td:first-child") || q("tr[data-judge-event][data-head=true] td:nth-child(2)");
      const firstCell = (row) => [...row.cells].find((td) => getComputedStyle(td).display !== "none");
      const rows = [...document.querySelectorAll("tr[data-judge-event]")];
      const tops = stats.map((el) => Math.round(box(el).top));
      return {
        statsInCard: !!q(".pf-card [data-judge-band].pf-stats-row"),
        labelsBeside: stats.every((el) => Math.abs(box(el.querySelector("b")).bottom - box(el.querySelector("span")).bottom) < 8),
        insideCard: out.length === 0,
        overflow: out.map((el) => el.textContent.trim()).join(", "),
        rulingsInCard: document.querySelectorAll(".pf-card [data-judge-tile]").length === 3,
        floatTop: box(q("[data-judge-float]")).top,
        cardBottom: card.bottom,
        sideBySide: pens.left >= months.right - 1,
        floatGround: getComputedStyle(q("[data-judge-float]")).backgroundColor,
        twoByTwo: tops[0] === tops[1] && tops[2] > tops[0] && tops[2] === tops[3],
        glassRows: rows.length > 0 && rows.every((row) => {
          const s = getComputedStyle(firstCell(row));
          return s.backdropFilter.includes("blur") || s.webkitBackdropFilter?.includes("blur");
        }),
        headLit: !!head && getComputedStyle(firstCell(head.parentElement)).backgroundImage.includes("242, 201, 76"),
        sideways: document.documentElement.scrollWidth > window.innerWidth,
        typeMark: !!q("[data-judge-type] svg"),
        recordWidth: box(q("[data-judge-record]")).width,
        recordTop: box(q("[data-judge-record]")).top,
        bandWidth: box(q("[data-judge-float]")).width,
        pensBottom: Math.max(months.bottom, pens.bottom),
        monthWidths: [...new Set([...document.querySelectorAll("[data-judge-months] .pf-month-dots")].map((el) => Math.round(box(el).width)))]
      };
    })()
  JS

  private

  def read_look
    assert_selector "[data-judge-float] [data-penalty-card]", count: 4
    page.evaluate_script(LOOK)
  end
end
