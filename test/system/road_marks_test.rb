# frozen_string_literal: true

require "application_system_test_case"

# The Road to Euro's marks on every screen (owner, 2026-12-16): the ticket's mark sits in the cover's top-left corner
# (owner on a phone, 2026-12-21; it was under the share button), clear of the name and the foot, so the date is never
# cut and the ticket keeps its height; the organizer's stat never pushes the page sideways.
class RoadMarksSystemTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength
  LOCALES = %w[en pt es].freeze

  # The qualifier's ticket against the plain one: the mark's box beside the share button and the name.
  TICKETS = <<~JS
    (([marked, plain]) => {
      const card = (slug) => [...document.querySelectorAll(`article.lp-evr[data-upcoming-event='${slug}']`)]
        .find((article) => article.getBoundingClientRect().width > 0);
      const box = (el) => el && el.getBoundingClientRect();
      const one = card(marked);
      const other = card(plain);
      one.scrollIntoView({ block: "center", inline: "center", behavior: "instant" });
      const mark = box(one.querySelector("[data-road-mark]"));
      const cover = box(one.querySelector(".lp-evr-cov"));
      const share = box(one.querySelector(".share-btn-cov"));
      const name = box(one.querySelector(".lp-evr-ovl"));
      const nameText = [...one.querySelectorAll(".lp-evr-ovl > *")].map(box);
      const date = one.querySelector("[data-ticket-date] > span");
      // Nothing covers the ×N (read just under its top edge).
      const holder = one.querySelector("[data-road-mark]");
      const pill = holder.querySelector("b").getBoundingClientRect();
      holder.style.pointerEvents = "auto";
      const seen = document.elementFromPoint(pill.left + pill.width / 2, pill.top + 3);
      holder.style.pointerEvents = "";
      return {
        countSeen: seen === holder.querySelector("b"),
        inCover: mark.left >= cover.left && mark.right <= cover.right && mark.top >= cover.top &&
                 mark.bottom <= cover.bottom,
        topLeft: mark.left - cover.left <= 14 && mark.top - cover.top <= 14 && mark.right <= share.left,
        clearOfName: nameText.every((line) => line.top >= mark.bottom || line.right <= mark.left),
        dateAsPlain: date.scrollWidth - date.clientWidth ===
          other.querySelector("[data-ticket-date] > span").scrollWidth -
          other.querySelector("[data-ticket-date] > span").clientWidth,
        sameHeight: Math.abs(box(one).height - box(other).height) < 0.5,
        sameDate: date.clientWidth === other.querySelector("[data-ticket-date] > span").clientWidth
      };
    })(arguments[0])
  JS

  setup do
    @organizer = event_organizers(:standard_organizer)
    @organizer.user.update_columns(handle: "road-org") if @organizer.user.handle.blank? # rubocop:disable Rails/SkipsModelValidations
    # A long name (two lines) and a two-digit count of a limited field, both tickets alike.
    @qualifier = tournament("Campeonato Nacional Portugal cEDH Lisboa Qualifier", tickets: 12)
    @plain = tournament("Campeonato Nacional Portugal cEDH Porto Qualifier")
  end

  teardown { page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride") }

  def tournament(name, tickets: nil)
    event = TournamentBuilder.build(players: 41, organizer: @organizer, state: :registration_open)
    start = Time.zone.local(2027, 6, 16, 10, 0)
    event.update_columns(name: name, slug: name.parameterize, road_ticket_count: tickets, start_time: start, # rubocop:disable Rails/SkipsModelValidations
                         end_time: start + 8.hours, participants_range: 2..128)
    event
  end

  # A played qualifier with 24 tickets, 12 given: the stat's longest line ("12 entregados · 12 por entregar").
  def big_road
    done = TournamentBuilder.build(players: 16, organizer: @organizer, state: :finished)
    done.update_columns(road_ticket_count: 24, start_time: 3.days.ago, end_time: 3.days.ago + 8.hours) # rubocop:disable Rails/SkipsModelValidations
    give_tickets(done, 12)
  end

  def give_tickets(event, count)
    event.event_participants.order(:id).first(count).each.with_index(1) do |entry, place|
      entry.update_column(:final_position, place) # rubocop:disable Rails/SkipsModelValidations
      event.road_tickets.create!(event_participant: entry, number: place)
    end
  end

  def screen(width)
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride",
                                    width: width, height: 900, deviceScaleFactor: 1, mobile: width < 640)
  end

  def no_sideways_scroll
    assert_operator page.evaluate_script("document.documentElement.scrollWidth - innerWidth"), :<=, 0
  end

  test "the ticket's mark sits on the cover, clear of everything, at every width" do
    [360, 390, 640, 768, 900, 1024, 1180, 1280, 1440].each do |width|
      screen(width)
      LOCALES.each do |locale|
        visit events_path(locale: locale)
        place = page.evaluate_script(TICKETS.sub("arguments[0]", [@qualifier.slug, @plain.slug].to_json))
        assert place.values.all?, "the mark is out of place at #{width} px (#{locale}): #{place}"
        no_sideways_scroll
      end
    end
  end

  # The owner's option C (2026-12-17): the logo and ×N side by side in one dark glass capsule, the share button's glass,
  # the number white on no ground (owner, same day: white, not gold).
  CAPSULE = <<~JS
    ((selector) => {
      const mark = [...document.querySelectorAll(selector)].find((el) => el.getBoundingClientRect().width > 0);
      mark.scrollIntoView({ block: "center", inline: "center", behavior: "instant" });
      const own = mark.getBoundingClientRect();
      const logo = mark.querySelector("img").getBoundingClientRect();
      const count = mark.querySelector("b");
      const number = count.getBoundingClientRect();
      const middle = (box) => box.top + box.height / 2;
      const style = getComputedStyle(mark);
      return { glass: style.backgroundColor, round: parseFloat(style.borderTopLeftRadius) >= own.height / 2 - 0.5,
               side: number.left >= logo.right, level: Math.abs(middle(logo) - middle(number)) < 1.5,
               inside: logo.left >= own.left && number.right <= own.right && logo.top >= own.top &&
                       logo.bottom <= own.bottom,
               ground: getComputedStyle(count).backgroundColor, colour: getComputedStyle(count).color };
    })(arguments[0])
  JS

  CAPSULE_LOOK = { "glass" => "rgba(20, 22, 25, 0.8)", "round" => true, "side" => true, "level" => true,
                   "inside" => true, "ground" => "rgba(0, 0, 0, 0)", "colour" => "rgb(255, 255, 255)" }.freeze

  test "the mark is one glass capsule, the logo and the number side by side, on tickets and circuit cards" do
    circuit = circuits(:standard_circuit)
    @qualifier.update_columns(circuit_id: circuit.id) # rubocop:disable Rails/SkipsModelValidations
    ticket = "article.lp-evr[data-upcoming-event='#{@qualifier.slug}'] [data-road-mark]"
    card = "a.circuit-card[data-circuit='#{circuit.id}'] [data-road-mark]"
    places = [[390, events_path, ticket], [1280, events_path, ticket], [360, circuits_path, card]]
    places.each do |width, path, selector|
      screen(width)
      visit path
      assert_selector selector, visible: :all
      look = page.evaluate_script(CAPSULE.sub("arguments[0]", selector.to_json))
      assert_equal CAPSULE_LOOK, look, "#{path} #{width}: #{look}"
    end
  end

  # Where the Road stat sits against the header card and the other figures.
  STAT = <<~JS
    (() => {
      const box = (el) => el.getBoundingClientRect();
      const card = box(document.querySelector("[data-organizer-header]"));
      const stat = document.querySelector("[data-stat=euro]");
      const text = [...stat.querySelectorAll("dd, dt")].every((el) => el.scrollWidth <= el.clientWidth + 1);
      const own = box(stat);
      const others = [...document.querySelectorAll("[data-organizer-stats] > div:not([data-stat=euro])")].map(box);
      // What shows (the logo, ×N and the line), not the stat's box, which spans the figures' whole row.
      const seen = [...stat.querySelectorAll("dd, dt")].map(box);
      return { inside: seen.every((part) => part.left >= card.left - 0.5 && part.right <= card.right + 0.5),
               text: text,
               oneRow: others.every((other) => Math.abs(other.top - others[0].top) < 1),
               below: others.every((other) => own.top >= other.bottom - 0.5),
               apart: others.every((o) => o.right <= own.left || o.left >= own.right || o.bottom <= own.top ||
                                          o.top >= own.bottom) };
    })()
  JS

  test "on a phone the Road stat takes its own row under the figures, inside the card" do
    big_road
    [390, 360].each do |width|
      use_phone_viewport(width: width)
      LOCALES.each do |locale|
        visit organizer_profile_path(@organizer.user.handle, locale: locale)
        assert_selector "[data-organizer-stats] [data-stat=euro]", visible: :visible
        place = page.evaluate_script(STAT)
        assert place.values.all?, "the Road stat is out of place at #{width} px (#{locale}): #{place}"
        no_sideways_scroll
      end
    end
  end

  test "from 640 px the Road stat sits among the figures, inside the card" do
    big_road
    [640, 768, 1024, 1279, 1280, 1440].each do |width|
      screen(width)
      LOCALES.each do |locale|
        visit organizer_profile_path(@organizer.user.handle, locale: locale)
        place = page.evaluate_script(STAT)
        keys = width < 1280 ? %w[inside text apart below oneRow] : %w[inside text apart oneRow]
        assert place.slice(*keys).values.all?, "out of place at #{width} px (#{locale}): #{place}"
        no_sideways_scroll
      end
    end
  end
end
