# frozen_string_literal: true

require "application_system_test_case"

# Owner on a phone, 2026-12-23: the search and what stands beside it (Grid · List on My events, Filters on Rankings and
# Circuits, the country on Organizers) stay under the top bar on the way down, as on /events. Computers are unchanged.
class PhoneBarsHeldTest < ApplicationSystemTestCase
  setup do
    @event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: :swiss)
    @user = @event.event_participants.first.player.user
    @user.update!(password: "password123")
  end

  BESIDE = { my_events: "[data-view-switch]", rankings: "[data-filter-fold-toggle]",
             circuits: "[data-filter-fold-toggle]", organizers: "select[name=country]" }.freeze
  PHONES = [[390, "en"], [360, "pt"], [360, "es"]].freeze

  BESIDE.each do |name, beside|
    test "#{name}: the search and what is beside it come down with the page" do
      sign_in_as(@user) if name == :my_events
      PHONES.each do |width, locale|
        use_phone_viewport(width: width, height: 640)
        visit public_send(:"#{name}_path", locale: locale)
        lengthen
        assert_no_selector ".phone-bar[data-stuck]"
        page.execute_script("window.scrollTo({ top: 900, behavior: 'instant' })")
        assert_selector ".phone-bar[data-stuck]"

        bar, search, other = boxes("input[type=search]", beside)
        where = "#{name} #{width} #{locale}"
        assert_in_delta 57, bar["top"], 1, where
        assert_operator bar["height"], :<=, 64, "#{where}: one row"
        assert_operator search["top"], :>=, 57, where
        assert_in_delta search["top"] + (search["height"] / 2), other["top"] + (other["height"] / 2), 4, where
        assert_operator other["right"], :<=, width, where
        assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth"), where
      end
    end
  end

  test "rankings: the filters open whole over the page from the held bar" do
    use_phone_viewport(width: 390, height: 640)
    visit rankings_path
    lengthen
    page.execute_script("window.scrollTo({ top: 900, behavior: 'instant' })")
    find(".phone-bar[data-stuck] [data-filter-fold-toggle]").click
    assert_selector ".filter-fold-panel[data-open]"
    page.document.synchronize(3) do
      panel = page.evaluate_script("document.querySelector('.filter-fold-panel').getBoundingClientRect().toJSON()")
      raise Capybara::ExpectationNotMet if (panel["right"] - 390).abs > 1

      assert_in_delta 0, panel["top"], 1
      assert_in_delta 640, panel["height"], 1
    end
  end

  test "on a tablet and a computer nothing of the phone's bar shows" do
    [[800, 900], [1440, 900]].each do |width, height|
      page.driver.browser.manage.window.resize_to(width, height)
      [rankings_path, circuits_path, organizers_path].each do |path|
        visit path
        lengthen
        page.execute_script("window.scrollTo({ top: 600, behavior: 'instant' })")
        held = page.evaluate_script("getComputedStyle(document.querySelector('.phone-bar')).top")
        assert_not_equal "57px", held, "#{path} at #{width}"
      end
    end
  end

  private

  # The fixtures make short pages: room under the list, inside the section the bar is held in.
  def lengthen
    page.execute_script(<<~JS)
      const bar = document.querySelector(".phone-bar");
      const room = document.createElement("div");
      room.style.height = "3000px";
      room.className = "col-span-full";
      let box = bar.parentElement;
      while (getComputedStyle(box).display === "contents" || box.matches(".rk-search, .me-head")) box = box.parentElement;
      box.append(room);
    JS
  end

  def boxes(*inside)
    page.evaluate_script(<<~JS)
      (() => { const bar = document.querySelector(".phone-bar[data-stuck]");
               return [bar, ...#{inside.to_json}.map((one) => bar.querySelector(one))]
                 .map((el) => el.getBoundingClientRect().toJSON()) })()
    JS
  end
end
