# frozen_string_literal: true

require "application_system_test_case"

# The list a field with choices opens is the site's own, on every browser; the field underneath stays the one that is
# sent (app/javascript/choice_list.js).
class ChoiceListTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength
  LIST = "[data-choice-list]"
  PRONOUNS = "select[name='user[pronouns]']"
  COUNTRY = "select[name='user[country]']"

  setup do
    @user = users(:player_one)
    @user.update!(country: "PT", pronouns: "she_her")
  end

  test "it opens on the choice made; picking another changes the field, tells the page and gives the focus back" do
    open_account
    page.execute_script(<<~JS)
      window.told = [];
      ["input", "change"].forEach((name) => document.addEventListener(name, (event) => told.push([name, event.target.name])));
    JS
    find(PRONOUNS).click

    assert_selector "#{LIST} [role=option]", count: User::PRONOUNS.size + 1
    assert_selector "#{LIST} [role=option][aria-selected=true]", count: 1, text: "she/her"
    pick "they/them"

    assert_no_selector LIST
    assert_equal "they_them", find(PRONOUNS).value
    assert_equal [["input", "user[pronouns]"], ["change", "user[pronouns]"]], page.evaluate_script("told")
    assert page.evaluate_script("document.activeElement === document.querySelector(\"#{PRONOUNS}\")")

    find(PRONOUNS).click
    pick "they/them"
    assert_equal 2, page.evaluate_script("told.length"), "the same choice tells nothing"
  end

  test "the keyboard: arrows, letters, Enter, and Escape that changes nothing" do
    open_account
    focus_on PRONOUNS
    keys :arrow_down
    assert_selector LIST
    keys :home, :arrow_down, :enter
    assert_equal User::PRONOUNS.first, find(PRONOUNS).value

    keys :space
    assert_selector LIST
    keys "t", "h"
    keys :enter
    assert_equal "they_them", find(PRONOUNS).value

    keys :arrow_up
    keys :home, :escape
    assert_no_selector LIST
    assert_equal "they_them", find(PRONOUNS).value
  end

  test "a long list has a search that ignores accents and says when there is nothing" do
    open_account
    find(COUNTRY).click
    assert page.evaluate_script("document.activeElement.matches('#{LIST} input')")
    keys "aland"
    assert_selector "#{LIST} [role=option]", count: 1, text: "Åland Islands"
    keys :enter
    assert_equal "AX", find(COUNTRY).value

    find(COUNTRY).click
    keys "zzzz"
    assert_selector "#{LIST} [role=status]", text: I18n.t("common.choice_none")
    assert_no_selector "#{LIST} [role=option]"
    keys :enter, :escape
    assert_equal "AX", find(COUNTRY).value

    find(PRONOUNS).click
    assert_no_selector "#{LIST} input"
  end

  test "a click outside only closes it" do
    open_account
    page.execute_script("window.pressed = 0; document.addEventListener('click', () => pressed++)")
    find(PRONOUNS).click
    before = page.evaluate_script("pressed")
    page.driver.browser.action.move_to(find("h1", match: :first).native).click.perform
    assert_no_selector LIST
    assert_equal before, page.evaluate_script("pressed")
    assert_equal "she_her", find(PRONOUNS).value
  end

  test "a filter picked there refreshes the list in place, the drawer still open" do
    TournamentBuilder.build(players: 2, organizer: event_organizers(:standard_organizer), state: :registration_open)
    visit events_path
    find("[data-filter-fold-toggle]").click
    find("form[data-filter-bar] select[name=players]").click
    assert_selector LIST
    sleep 0.4 # the drawer was still sliding in
    assert_equal 0, page.evaluate_script(<<~JS)
      Math.round(document.querySelector("#{LIST} > div").getBoundingClientRect().left - document.querySelector("select[name=players]").getBoundingClientRect().left)
    JS
    pick "50+ players"
    assert_current_path(/players=50/)
    assert_selector "form[data-filter-bar] select[name=players]", visible: :visible
    assert_equal "50", find("form[data-filter-bar] select[name=players]").value
  end

  test "in a window over the page, Escape and a click outside close the list and leave the window" do
    WaitlistSignup.create!(name: "Player One", email: @user.email_address)
    sign_in_as users(:admin_user)
    visit admin_organizers_path
    within("tr[data-signup]", match: :first) { click_button "Approve" }
    language = "dialog[open] select[name=language]"
    find(language).click
    assert_selector "dialog[open] #{LIST}"
    keys :escape
    assert_no_selector LIST
    assert_selector "dialog[open]"

    find(language).click
    page.driver.browser.action.move_to_location(5, 5).click.perform
    assert_no_selector LIST
    assert_selector "dialog[open]"

    find(language).click
    pick "Español"
    assert_equal "es", find(language).value
  end

  test "a field that cannot be changed opens nothing; a field taken off the page takes its list along" do
    open_account
    page.execute_script("document.querySelector(\"#{PRONOUNS}\").disabled = true")
    page.driver.browser.action.move_to(find(PRONOUNS, visible: :all).native).click.perform
    assert_no_selector LIST

    find(COUNTRY).click
    assert_selector LIST
    page.execute_script("document.querySelector(\"#{COUNTRY}\").remove()")
    assert_no_selector LIST
  end

  test "a finger: a tap opens it and never the phone's own, a slide opens nothing" do
    use_phone_viewport(width: 390, height: 844)
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: true, maxTouchPoints: 5)
    open_account
    show_field COUNTRY
    tap(COUNTRY, slide: 60)
    assert_no_selector LIST
    wait_until_still
    show_field COUNTRY
    tap(COUNTRY)
    assert_selector LIST
    assert page.evaluate_script("document.activeElement.matches('#{LIST} [role=listbox]')"), "no keyboard by itself"
    tap("#{LIST} [role=option]:nth-of-type(3)")
    assert_no_selector LIST
    assert_equal "ES", find(COUNTRY).value
    assert page.evaluate_script("document.activeElement === document.querySelector(\"#{COUNTRY}\")"),
           "the next Tab goes on"
  ensure
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: false)
  end

  # The list is laid on the screen: on a page moving under it, it came off its field and jumped after it.
  test "the page behind stands still while the list is open, and a slide outside closes it" do
    use_phone_viewport
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: true, maxTouchPoints: 5)
    open_account
    show_field PRONOUNS
    wait_until_still
    tap(PRONOUNS)
    assert_selector LIST
    stood = page.evaluate_script("scrollY")

    slide(*middle("#{LIST} [role=option]:last-child"), by: 80)
    wheel(*middle("#{LIST} [role=option]"))
    wheel(195, 90)
    assert_equal stood, page.evaluate_script("scrollY")
    assert_selector LIST

    slide(195, 180, by: 80)
    assert_equal stood, page.evaluate_script("scrollY")
    assert_no_selector LIST
    slide(195, 180, by: 80)
    assert_operator page.evaluate_script("scrollY"), :>, stood, "the page moves again"
  ensure
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: false)
  end

  test "a list longer than its box still moves under the finger" do
    use_phone_viewport
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: true, maxTouchPoints: 5)
    open_account
    show_field COUNTRY
    wait_until_still
    tap(COUNTRY)
    rows = "document.querySelector('#{LIST} [role=listbox]').scrollTop"
    before = page.evaluate_script(rows)
    stood = page.evaluate_script("scrollY")
    slide(*middle("#{LIST} [role=listbox]"), by: 80)
    assert_operator page.evaluate_script(rows), :>, before
    assert_equal stood, page.evaluate_script("scrollY")
  ensure
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: false)
  end

  test "it stays inside the screen from every field of a form, in every language" do
    sign_in_as users(:organizer_user)
    [[360, 640, :pt], [390, 844, :es], [1280, 720, :en]].each do |width, height, locale|
      use_phone_viewport(width: width, height: height)
      visit new_organizer_tournament_path(locale: locale)
      assert_selector "select[name='tournament[country]']"
      assert_empty page.evaluate_async_script(<<~JS), "#{width} px, #{locale}"
        const done = arguments[0], bad = [];
        (async () => {
          for (const select of [...document.querySelectorAll("select")].filter((el) => el.checkVisibility() && !el.disabled)) {
            for (const block of ["start", "center", "end"]) {
              select.scrollIntoView({ block });
              select.dispatchEvent(new MouseEvent("mousedown", { bubbles: true, cancelable: true, button: 0 }));
              select.dispatchEvent(new MouseEvent("click", { bubbles: true, cancelable: true, button: 0 }));
              await new Promise(requestAnimationFrame);
              const box = document.querySelector("#{LIST} > div")?.getBoundingClientRect();
              const chosen = document.querySelector("#{LIST} [aria-selected=true]")?.getBoundingClientRect();
              if (!box || box.left < 7 || box.right > innerWidth - 7 || box.top < 7 || box.bottom > innerHeight - 7 || box.height < 60 ||
                  (chosen && (chosen.top < box.top || chosen.bottom > box.bottom + 1))) bad.push([select.name, block, box && [box.left, box.top, box.right, box.bottom].map(Math.round)]);
              document.querySelector("#{LIST}")?.click();
            }
          }
          done(bad);
        })();
      JS
    end
  end

  test "a live refresh with the list open: the row picked is the choice made, not the one now in its place" do
    open_account
    find(PRONOUNS).click
    assert_selector "#{LIST} [role=option]", text: "they/them"
    page.execute_script(<<~JS, PRONOUNS)
      const select = document.querySelector(arguments[0]), first = select.options[1];
      const rest = [...select.options].slice(1).map((option) => [option.value, option.text]).slice(1);
      rest.forEach(([value, text], n) => { select.options[n + 1].value = value; select.options[n + 1].text = text; });
      select.options[select.options.length - 1].remove();
    JS
    assert_no_selector "#{LIST} [role=option]", text: "he/him", exact_text: true
    pick "they/them"
    assert_equal "they_them", find(PRONOUNS).value
  end

  test "the search finds a group by its name and the choice that stands for all" do
    users(:organizer_user).update!(country: "PT")
    sign_in_as users(:organizer_user)
    visit new_organizer_tournament_path
    find("select[name='tournament[time_zone]']").click
    keys "portugal"
    assert_selector "#{LIST} [role=option]", text: "Azores"
    assert_selector "#{LIST} [role=option]", text: "Madeira"
    keys :escape

    page.execute_script(<<~JS)
      const all = document.querySelector("select[name='tournament[country]']").options[0];
      all.value = ""; all.label = "All countries";
    JS
    find("select[name='tournament[country]']").click
    keys "all c"
    assert_selector "#{LIST} [role=option]", count: 1, text: "All countries"
  end

  test "words selected in the search with the mouse let go outside keep the list open" do
    open_account
    find(COUNTRY).click
    keys "port"
    box = find("#{LIST} input").native
    page.driver.browser.action.move_to(box).click_and_hold.move_by(0, -60).release.perform
    assert_selector "#{LIST} [role=option]", text: "Portugal"
  end

  test "Back on Android closes the list and leaves the window and the page" do
    open_account
    find(PRONOUNS).click
    assert_selector LIST
    # What Back does there: a request to close that no key handler sees.
    page.execute_script(<<~JS)
      addEventListener("keydown", (event) => event.stopImmediatePropagation(), { capture: true, once: true });
    JS
    keys :escape
    assert_no_selector LIST
  end

  test "on an iPhone the swipe from the side stays off with a list open; a finger that stops the page opens nothing" do
    use_phone_viewport(width: 390, height: 844)
    open_account
    as_iphone
    finger = <<~JS
      window.finger = (target, name, x, y) => {
        const touch = new Touch({ identifier: 1, target, clientX: x, clientY: y });
        const event = new TouchEvent(name, { bubbles: true, cancelable: true, touches: name === "touchend" ? [] : [touch], changedTouches: [touch] });
        target.dispatchEvent(event);
        return event.defaultPrevented;
      };
    JS
    page.execute_script(finger)
    show_field COUNTRY
    page.execute_script(<<~JS, COUNTRY)
      const select = document.querySelector(arguments[0]);
      document.dispatchEvent(new Event("scroll"));
      finger(select, "touchstart", 100, 100); finger(select, "touchend", 100, 100);
    JS
    assert_no_selector LIST
    page.execute_script(<<~JS, COUNTRY)
      const select = document.querySelector(arguments[0]);
      setTimeout(() => { finger(select, "touchstart", 100, 100); finger(select, "touchend", 100, 100); }, 200);
    JS
    assert_selector LIST
    assert page.evaluate_script("finger(document.querySelector('#{LIST}'), 'touchstart', 6, 400)")
  end

  test "the answer to an earlier filter leaves the list open" do
    visit events_path
    find("[data-filter-fold-toggle]").click
    find("form[data-filter-bar] select[name=players]").click
    assert_selector LIST
    page.execute_script("document.dispatchEvent(new CustomEvent('turbo:before-cache'))")
    pick "20+ players"
    assert_current_path(/players=20/)
  end

  test "Tab takes the choice reached and goes on; a key held down is one press" do
    open_account
    focus_on PRONOUNS
    page.execute_script(<<~JS)
      window.hold = (key) => [false, true, true, true].forEach((repeat) =>
        document.activeElement.dispatchEvent(new KeyboardEvent("keydown", { key, repeat, bubbles: true, cancelable: true })));
      hold(" ");
    JS
    assert_selector LIST
    keys :home, :arrow_down, :tab
    assert_no_selector LIST
    assert_equal User::PRONOUNS.first, find(PRONOUNS).value
    assert_not page.evaluate_script(<<~JS, PRONOUNS)
      [document.body, document.querySelector(arguments[0])].includes(document.activeElement)
    JS
  end

  test "drawn over its field on a low screen, the second tap of a double one chooses nothing" do
    use_phone_viewport(width: 844, height: 300)
    open_account
    show_field COUNTRY
    rows = page.evaluate_script(<<~JS, COUNTRY)
      ((select) => {
        const press = (el) => ["mousedown", "click"].forEach((name) => el.dispatchEvent(new MouseEvent(name, { bubbles: true, cancelable: true })));
        press(select);
        const rows = document.querySelectorAll("#{LIST} [role=option]");
        rows[4].click();
        return rows.length;
      })(document.querySelector(arguments[0]))
    JS
    assert_operator rows, :>, 100
    assert_equal "PT", find(COUNTRY, visible: :all).value
    sleep 0.45
    find("#{LIST} [role=option]", match: :first, text: "Spain").click
    assert_equal "ES", find(COUNTRY).value
  end

  test "an iPad's keyboard goes on from the field after a choice" do
    open_account
    as_iphone
    focus_on PRONOUNS
    keys :space
    assert_selector LIST
    keys :arrow_down, :enter
    assert_no_selector LIST
    assert_not page.evaluate_script("document.activeElement === document.body")
    keys :tab
    follows = page.evaluate_script(<<~JS, PRONOUNS)
      !!(document.querySelector(arguments[0]).compareDocumentPosition(document.activeElement) & Node.DOCUMENT_POSITION_FOLLOWING)
    JS
    assert follows
  end

  private

  def open_account
    sign_in_as @user
    visit account_path(section: "profile")
    assert_selector PRONOUNS
  end

  def pick(text)
    find("#{LIST} [role=option]", text: text, exact_text: true).click
  end

  def show_field(selector)
    page.execute_script(
      "document.querySelector(arguments[0]).scrollIntoView({ block: 'center', behavior: 'instant' })", selector
    )
  end

  # After a slide the page goes on by itself for a moment, and a tap then only stops it.
  def wait_until_still
    page.evaluate_async_script(<<~JS)
      const done = arguments[0];
      let quiet = setTimeout(done, 300);
      addEventListener("scroll", () => { clearTimeout(quiet); quiet = setTimeout(done, 300); }, true);
    JS
  end

  def focus_on(selector)
    page.execute_script("document.querySelector(arguments[0]).focus()", selector)
  end

  def keys(*pressed)
    page.driver.browser.action.send_keys(*pressed).perform
  end

  def middle(selector)
    page.evaluate_script(<<~JS, selector)
      ((box) => [box.left + box.width / 2, box.top + box.height / 2])(document.querySelector(arguments[0]).getBoundingClientRect())
    JS
  end

  # A finger going up in small steps, as a real one.
  def slide(from_left, from_top, by:)
    finger_at("touchStart", from_left, from_top)
    (10..by).step(10) { |gone| finger_at("touchMove", from_left, from_top - gone) }
    page.driver.browser.execute_cdp("Input.dispatchTouchEvent", type: "touchEnd", touchPoints: [])
    wait_until_still
  end

  def finger_at(type, left, top)
    page.driver.browser.execute_cdp("Input.dispatchTouchEvent", type: type, touchPoints: [{ x: left, y: top }])
  end

  def wheel(left, top)
    page.driver.browser.execute_cdp("Input.dispatchMouseEvent", type: "mouseWheel", x: left, y: top,
                                                                deltaX: 0, deltaY: 200)
    wait_until_still
  end

  def tap(selector, slide: 0)
    x, y = middle(selector)
    browser = page.driver.browser
    browser.execute_cdp("Input.dispatchTouchEvent", type: "touchStart", touchPoints: [{ x: x, y: y }])
    if slide.positive?
      browser.execute_cdp("Input.dispatchTouchEvent", type: "touchMove", touchPoints: [{ x: x, y: y - slide }])
    end
    browser.execute_cdp("Input.dispatchTouchEvent", type: "touchEnd", touchPoints: [])
  end
end
