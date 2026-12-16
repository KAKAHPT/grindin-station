# frozen_string_literal: true

require "application_system_test_case"

# Organizer mode's dashboard on the owner's iPhone (2026-12-16): the bar's place and counts ran together ("Lisbon18
# Tournaments", a count line starting with a dot, "1 Circuits"), and the activity's Filter menu was cut at the page's
# end. The place sits on its own line, the counts on the next with room between them and no dots, a single count in
# the singular; the menu opens where it fits, every kind visible.
class OrganizerDashboardBarTest < ApplicationSystemTestCase
  SIZES = [[[393, 852], :en], [[360, 780], :pt], [[390, 844], :es], [[1280, 960], :en]].freeze

  BAR = <<~JS
    (() => {
      const r = (el) => el.getBoundingClientRect();
      const name = r(document.querySelector(".od3-name"));
      const place = r(document.querySelector(".od3-place"));
      const kinds = [...document.querySelectorAll("[data-dashboard-pills] .od3-sub-it")].map((item) => {
        const box = r(item);
        return { left: box.left, right: box.right, top: box.top, bottom: box.bottom, height: box.height,
                 dot: getComputedStyle(item, "::before").content, text: item.textContent.replace(/\\s+/g, " ").trim() };
      });
      const bar = r(document.querySelector("[data-dashboard-profile]"));
      return { name: [name.left, name.bottom], place: [place.left, place.right, place.top, place.bottom],
               kinds, bar: [bar.left, bar.right] };
    })()
  JS

  # Every menu item answers a tap at its centre: nothing clips it or lies over it.
  MENU_SHOWN = <<~JS
    [...document.querySelectorAll("[data-act-filter-menu] [data-act-filter]")].map((item) => {
      const r = item.getBoundingClientRect();
      const hit = document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2);
      return [item.dataset.actFilter, !!hit && item.contains(hit)];
    })
  JS

  setup do
    @organizer = event_organizers(:standard_organizer)
    @organizer.update!(location: "Lisbon")
    3.times { TournamentBuilder.build(players: 4, organizer: @organizer) }
    # As on the owner's staging: nothing waits and nothing new, so the activity box is short and ends the page.
    ActivityDismissal.dismiss!(users(:organizer_user), "all", now: 1.second.from_now)
    sign_in_as users(:organizer_user)
  end

  test "the place has its own line and the counts the next, each whole, no dots, the singular for one" do
    circuits = @organizer.circuits.count
    SIZES.each do |(width, height), locale|
      use_phone_viewport(width: width, height: height)
      visit organizer_root_path(locale: locale)
      bar = page.evaluate_script(BAR)
      kinds = bar["kinds"]
      label = "#{width} px (#{locale})"

      assert_in_delta bar["name"][0], bar["place"][0], 1, "the place does not start under the name at #{label}"
      kinds.each do |kind|
        assert_operator kind["top"], :>=, bar["place"][3] - 1, "#{kind['text']} shares the place's line at #{label}"
        assert_includes %w[none normal], kind["dot"], "#{kind['text']} has a dot at #{label}"
        assert_operator kind["height"], :<, 24, "#{kind['text']} breaks in two at #{label}"
        assert_operator kind["right"], :<=, bar["bar"][1], "#{kind['text']} runs out of the bar at #{label}"
      end
      line_starts = kinds.each_with_index.select { |kind, i| i.zero? || kind["top"] > kinds[i - 1]["top"] + 2 }
      line_starts.each do |kind, _|
        assert_in_delta bar["place"][0], kind["left"], 1, "a line of counts starts off the name's edge at #{label}"
      end
      assert_equal 1, circuits
      assert_equal I18n.t("organizer.dashboard.kind_count.circuits", count: 1, locale: locale),
                   kinds.last["text"].delete_prefix("1 "), "one circuit is not in the singular at #{label}"
    end
  end

  # Where the menu opened against the button: [menu top, menu height, button top, button bottom, screen height].
  MENU_PLACE = <<~JS
    (() => { const m = document.querySelector("[data-act-filter-menu]").getBoundingClientRect();
             const b = document.querySelector("[data-act-filter-toggle]").getBoundingClientRect();
             return [m.top, m.height, b.top, b.bottom, window.innerHeight]; })()
  JS

  test "the activity's Filter menu shows every kind, on a phone and on a computer" do
    [[393, 852], [360, 780], [1024, 768], [1280, 960]].each do |width, height|
      use_phone_viewport(width: width, height: height)
      visit organizer_root_path
      toggle = find("[data-act-filter-toggle]")
      page.execute_script("arguments[0].scrollIntoView({ block: 'center' })", toggle)
      assert_selector ".od3-act [data-act-none]"
      assert_selector ".od3-act [data-alerts-empty]"
      toggle.click
      assert_selector "[data-act-filter-menu][data-open=true]"

      # Inside the activity's glass its own blur does nothing (a glass in a glass), so the text behind showed
      # through: the menu is solid.
      assert_equal "rgb(28, 31, 35)", page.evaluate_script(
        "getComputedStyle(document.querySelector('[data-act-filter-menu]')).backgroundColor"
      ), "the menu lets the page show through at #{width} px"

      # Downwards whenever the screen has room under the button, even past the end of the page's content.
      top, tall, _button_top, button_bottom, screen = page.evaluate_script(MENU_PLACE)
      if button_bottom + 6 + tall <= screen
        assert_operator top, :>=, button_bottom, "the menu opened upwards with room under it at #{width} px"
      end

      shown = page.evaluate_script(MENU_SHOWN)
      assert_equal %w[all needs players rounds results], shown.map(&:first)
      shown.each { |kind, visible| assert visible, "#{kind} is cut or covered at #{width} px" }

      find("[data-act-filter-menu] [data-act-filter=results]").click
      assert_selector ".od3-act[data-filter=results]"
      assert_selector "[data-act-filter-menu][data-open=false]", visible: :all
    end
  end
end
