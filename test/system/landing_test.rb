# frozen_string_literal: true

require "application_system_test_case"

class LandingTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength
  test "the landing renders, joins the organizers' list in place and logs no console error" do
    page.driver.browser.logs.get(:browser) # drain what earlier tests in this browser logged
    visit root_path

    assert_selector "h1", text: "No one sits"
    within("[data-home-section=pairings]") { assert_text "Points first" }

    within("[data-organizers-box]") do
      fill_in "waitlist_signup_name", with: "Ana"
      fill_in "waitlist_signup_email", with: "ana@example.com"
      select "Store", from: "waitlist_signup_kind"
      select "3–5 per month", from: "waitlist_signup_events_per_month"
      select "16–32 players", from: "waitlist_signup_players_per_event"
      fill_in "waitlist_signup_description", with: "Store in Lisbon, cEDH on Fridays, about 24 players each time."
      click_on "Join the waiting list"
      assert_text "You're on the list"
    end
    assert_current_path root_path
    assert WaitlistSignup.exists?(email: "ana@example.com", kind: "store", events_per_month: "3_5")

    errors = page.driver.browser.logs.get(:browser).select { |entry| entry.level == "SEVERE" }.map(&:message)
    assert_empty errors, "console errors on the landing"
  end

  # The films never make a sound on the site, and a film only plays while it is on screen.
  test "a film plays muted while it is on screen and stops when scrolled away" do
    visit root_path

    page.execute_script("document.querySelector('video[data-home-film=tour]').scrollIntoView({ block: 'center' })")
    assert_eventually { !film(:tour)["paused"] }
    assert film(:tour)["muted"]

    page.execute_script("document.querySelector('[data-home-section=pairings]').scrollIntoView({ block: 'end' })")
    assert_eventually { film(:tour)["paused"] }
  end

  test "a tap on a tour chapter moves the film there and lights that chapter" do
    visit root_path
    page.execute_script("document.querySelector('[data-home-section=tour]').scrollIntoView({ block: 'center' })")

    within("[data-home-section=tour]") do
      assert_selector "[data-chapter=site].on"
      find("[data-chapter=judges] button").click
      assert_selector "[data-chapter=judges].on"
      assert_selector "[data-chapter].on", count: 1
    end
    assert_operator page.evaluate_script("document.querySelector('video[data-home-film=tour]').currentTime"), :>=, 62
  end

  # No box: the title white like the others, the fields glass, and only the button orange.
  test "the organizers' part has no box, a white title and an orange button, also on a phone" do
    [nil, :phone].each do |screen|
      use_phone_viewport if screen
      visit root_path

      look = page.evaluate_script(<<~JS)
        (() => {
          document.querySelectorAll("input").forEach((node) => { node.style.transition = "none" }) // it changes colour softly
          const part = document.querySelector("[data-organizers-box] .hc-org-in"), of = (node) => getComputedStyle(node)
          const boxes = [part, part.querySelector("#waitlist")].map((node) => [of(node).backgroundColor,
            of(node).backgroundImage, of(node).boxShadow, of(node).borderTopWidth, of(node).paddingLeft])
          const field = of(part.querySelector("input[type=email]"))
          return { boxes, title: of(part.querySelector("h2")).color, field: field.backgroundColor, text: field.color,
                   button: of(part.querySelector("input[type=submit]")).backgroundColor }
        })()
      JS
      assert_equal [["rgba(0, 0, 0, 0)", "none", "none", "0px", "0px"]], look["boxes"].uniq, screen.inspect
      assert_equal "rgb(255, 255, 255)", look["title"], screen.inspect
      assert_equal "rgba(255, 255, 255, 0.06)", look["field"], screen.inspect
      assert_equal "rgb(255, 255, 255)", look["text"], screen.inspect
      assert_equal "rgb(251, 146, 60)", look["button"], screen.inspect
    end
  end

  # A select cuts its question without a sign of it, so the words are measured. Every row ends on one edge.
  test "the form's questions fit their fields and the rows end together, in every width and language" do
    [[360, "pt"], [390, "es"], [768, "pt"], [1024, "pt"], [1024, "es"], [1440, "pt"]].each do |width, locale|
      use_phone_viewport(width: width, height: 900)
      visit root_path(locale: locale)
      at = "#{width} px, #{locale}"
      cut, starts, ends = page.evaluate_script(<<~JS)
        (() => {
          const form = document.querySelector("#waitlist form"), pen = document.createElement("canvas").getContext("2d")
          const cut = [...form.querySelectorAll("select")].flatMap((select) => {
            const style = getComputedStyle(select), room = select.clientWidth - parseFloat(style.paddingLeft) - 36
            pen.font = `${style.fontWeight} ${style.fontSize} ${style.fontFamily}`
            return [...select.options].filter((option) => pen.measureText(option.text).width > room).map((option) => option.text)
          })
          const edge = form.getBoundingClientRect(), rows = {}
          form.querySelectorAll(".field-input, input[type=submit]").forEach((node) => {
            const box = node.getBoundingClientRect(), row = rows[Math.round(box.bottom)] ||= []; row.push(box) })
          const all = Object.values(rows)
          return [cut, all.slice(0, -1).map((row) => Math.round(Math.min(...row.map((box) => box.left)) - edge.left)),
                  all.map((row) => Math.round(edge.right - Math.max(...row.map((box) => box.right))))]
        })()
      JS
      assert_empty cut, at
      assert_equal [0], starts.uniq, at
      assert_equal [0], ends.uniq, at
    end
  end

  test "the tour film is as big as the Stream Kit's on a computer, with its chapters at the left" do
    page.current_window.resize_to(1440, 960)
    visit root_path

    tour, kit, chapter = page.evaluate_script(<<~JS)
      ["video[data-home-film=tour]", ".hc-film-kit video", "[data-chapter]"].map((name) => {
        const box = document.querySelector(name).getBoundingClientRect(); return [box.left, box.right, box.height].map(Math.round) })
    JS
    assert_equal kit, tour
    assert_operator chapter[1], :<, tour[0]
  end

  test "in full screen the whole film shows on a screen wider than the film" do
    use_phone_viewport(width: 844, height: 390)
    visit root_path
    page.execute_script("document.querySelector('[data-home-section=tour]').scrollIntoView({ block: 'center' })")
    find(".hc-full").click
    assert_eventually do
      page.evaluate_script(<<~JS)
        (() => { const film = document.querySelector("video[data-home-film=tour]").getBoundingClientRect()
                 return document.fullscreenElement !== null && film.height <= innerHeight + 1 })()
      JS
    end
  end

  test "the tour film fills the screen and closes again" do
    visit root_path
    page.execute_script("document.querySelector('[data-home-section=tour]').scrollIntoView({ block: 'center' })")

    assert_selector ".hc-full", exact_text: "Full screen"
    find(".hc-full").click
    assert_eventually { page.evaluate_script("document.fullscreenElement?.matches('.hc-film-tour') === true") }
    assert_selector ".hc-full", exact_text: "Close"
    find(".hc-full").click
    assert_eventually { page.evaluate_script("document.fullscreenElement === null") }
    assert_selector ".hc-full", exact_text: "Full screen"
  end

  # A film that waits for a tap has the player's own controls, with their own full screen.
  test "a film with the player's controls has no full screen button over it" do
    visit root_path
    assert_button "Full screen"
    page.execute_script("document.querySelector('video[data-home-film=tour]').controls = true")
    assert_no_button "Full screen"
  end

  test "the signed-in notice beside the account menu leaves on its own" do
    sign_in_as users(:organizer_user)

    assert_selector "#notices [data-flash=notice][data-controller=flash][data-flash-after-value='4000']"
    assert_no_selector "[data-flash=notice]", wait: 7
  end

  test "the pairings have no box of their own nor inside, on a phone and on a computer" do
    [[390, 844], [1280, 900]].each do |width, height|
      use_phone_viewport(width: width, height: height)
      visit root_path
      looks = page.evaluate_script(<<~JS)
        [...document.querySelectorAll("[data-home-section=pairings], [data-home-section=pairings] :is(div, p, ol, li)")]
          .map((part) => { const own = getComputedStyle(part); return [own.backgroundColor, own.backgroundImage, own.boxShadow] })
      JS
      assert_equal [["rgba(0, 0, 0, 0)", "none", "none"]], looks.uniq
      assert_equal width, page.evaluate_script("document.documentElement.scrollWidth")
    end
  end

  private

  def film(name)
    page.evaluate_script("(() => { const v = document.querySelector('video[data-home-film=#{name}]'); " \
                         "return { muted: v.muted, paused: v.paused } })()")
  end

  def assert_eventually(seconds = 5)
    deadline = Time.current + seconds
    sleep 0.1 until yield || Time.current > deadline
    assert yield, "never became true"
  end
end
