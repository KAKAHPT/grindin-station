# frozen_string_literal: true

require "test_helper"
require "support/near_places"

# Near me on /events, /circuits and /organizers: only with the place the browser gave (a cookie) and a distance.
class NearMeListsTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
  include NearPlaces

  setup { Event.update_all(unlisted: true) } # rubocop:disable Rails/SkipsModelValidations -- only this test's events

  def shown = css_select("[data-upcoming-event] .lp-evr-t a").map { |link| link.text.strip }

  test "/events lists what is within the distance, nearest first, each with how far it is" do
    event_in("Porto", "Porto Cup", starts: 1.day.from_now)
    event_in("Setúbal", "Setúbal Cup", starts: 2.days.from_now, featured: true)
    event_in("Lisboa", "Lisboa Cup", starts: 3.days.from_now)
    event_in(nil, "Nowhere Cup")
    in_lisbon

    get events_path(near: "50", sort: "near", locale: :en)

    assert_response :success
    assert_equal ["Lisboa Cup", "Setúbal Cup"], shown
    assert_select "[data-ticket-city]", text: /Lisboa · less than 2 km away/
    assert_select "[data-ticket-city]", text: /Setúbal · 3\d km away/
    assert_select "[data-chip]", text: /Near me\s+Within 50 km/
    assert_select "input[data-near-me-target=switch][checked]"
    assert_select "select[name=near]:not([disabled]) option[selected][value='50']"
    assert_select "[data-featured-strip]", count: 0
    assert_select "[data-filter-count]", text: "2 events"
  end

  test "/events by date keeps the date's order within the distance, and the list view says how far too" do
    event_in("Setúbal", "Setúbal Cup", starts: 2.days.from_now)
    event_in("Lisboa", "Lisboa Cup", starts: 3.days.from_now)
    in_lisbon

    get events_path(near: "50", sort: "date", view: "list", locale: :en)

    assert_equal ["Setúbal Cup", "Lisboa Cup"], css_select("[data-event-row] h3 > a").map(&:text)
    assert_select "[data-event-row] [data-near-km]", text: /km away/, count: 2
  end

  test "without the browser's place the address alone filters nothing and nothing says near" do
    event_in("Porto", "Porto Cup")

    get events_path(near: "25", sort: "near", locale: :en)

    assert_equal ["Porto Cup"], shown
    assert_select "[data-chip]", count: 0
    assert_select "input[data-near-me-target=switch]:not([checked])"
    assert_select "select[name=near][disabled]"
    assert_select "[data-near-me-lost-value=true]"
    assert_select "select[name=sort] option[selected][value=date]"
  end

  test "the other filters and the pages keep near me, and its chip takes it off with its order" do
    event_in("Lisboa", "Lisboa Cup")
    in_lisbon

    get events_path(near: "100", sort: "near", players: 20, locale: :en)

    assert_select "[data-list-empty]"
    chips = css_select("[data-filter-chips] a").to_h { |link| [link["aria-label"] || link.text, link["href"]] }
    assert_equal({ "players" => "20" }, query_of(chips.fetch("Remove Near me")).slice("near", "sort", "players"))
    assert_equal({ "near" => "100", "sort" => "near" },
                 query_of(chips.fetch("Remove Players")).slice("near", "sort", "players"))
    assert_empty query_of(chips.fetch("Clear all")).slice("near", "sort", "players")
    past = css_select("[data-list-filter] a").last["href"]
    assert_equal %w[100 near past], query_of(past).values_at("near", "sort", "filter")
  end

  test "/circuits keeps the circuits whose next event is within the distance, nearest first" do
    porto, lisboa, setubal, over = %w[Porto Lisboa Setúbal Over].map { |name| circuit("#{name} Series") }
    event_in("Porto", "Porto 1", circuit: porto)
    event_in("Lisboa", "Lisboa 1", circuit: lisboa)
    event_in("Setúbal", "Setúbal 1", circuit: setubal, starts: 1.day.from_now)
    event_in("Porto", "Setúbal 2", circuit: setubal, starts: 9.days.from_now)
    event_in("Lisboa", "Over 1", circuit: over, starts: 9.days.ago, state: "finished")
    in_lisbon

    get circuits_path(near: "100", sort: "near", locale: :en)

    assert_equal ["Lisboa Series", "Setúbal Series"], css_select(".circuit-card .cc-name").map(&:text)
    assert_select "[data-circuit='#{setubal.id}'] [data-circuit-next]", text: /Setúbal · .+ · 3\d km away/
    assert_select "[data-chip]", text: /Near me/

    get circuits_path(near: "any", sort: "near", locale: :en)
    assert_equal ["Lisboa Series", "Setúbal Series", "Porto Series"], css_select(".circuit-card .cc-name").map(&:text)
  end

  test "/circuits measures to the very event the card names, not to one being played or without a place" do
    running, unplaced = %w[Running Unplaced].map { |name| circuit("#{name} Series") }
    event_in("Lisboa", "Long league", type: League, circuit: running, state: "play",
                                      starts: 20.days.ago, end_time: 60.days.from_now)
    event_in("Porto", "Porto stop", circuit: running, starts: 6.days.from_now)
    event_in(nil, "Nowhere stop", circuit: unplaced, starts: 1.day.from_now)
    event_in("Lisboa", "Later stop", circuit: unplaced, starts: 9.days.from_now)
    in_lisbon

    get circuits_path(near: "25", locale: :en)
    assert_select ".circuit-card", count: 0

    get circuits_path(near: "any", locale: :en)
    assert_equal ["Running Series"], css_select(".circuit-card .cc-name").map(&:text)
    assert_select "[data-circuit-next]", text: /Porto · .+ · 27\d km away/
  end

  test "/circuits: with every event played, the final still to play is where the circuit is" do
    ended = circuit("Ended Series")
    event_in("Porto", "Stop", circuit: ended, starts: 9.days.ago, state: "finished")
    ended.update!(ending: "final", final_event: event_in("Lisboa", "The Final"), final_spots: 8)
    in_lisbon

    get circuits_path(near: "25", locale: :en)

    assert_select "[data-circuit='#{ended.id}'] [data-circuit-final]", text: /Lisboa · .+ · less than 2 km away/
  end

  test "/circuits: a final that is another circuit's next event is near for both, and needs nothing else" do
    shared = event_in("Lisboa", "Shared", circuit: circuit("Host Series"))
    circuit("Guest Series").update!(ending: "final", final_event: shared, final_spots: 8)
    in_lisbon

    get circuits_path(near: "25", locale: :en)

    assert_equal ["Guest Series", "Host Series"], css_select(".circuit-card .cc-name").map(&:text).sort
    assert_select ".circuit-card .cc-foot [data-near-km]", count: 2
  end

  test "/organizers keeps who has an event to come within the distance, and shows the nearest one" do
    north, south, = organizers("North Games", "South Games", "Quiet Games")
    event_in("Porto", "Porto Cup", organizer: north)
    event_in("Porto", "South in Porto", organizer: south, starts: 1.day.from_now)
    event_in("Setúbal", "South in Setúbal", organizer: south, starts: 9.days.from_now)
    in_lisbon

    get organizers_path(near: "100", sort: "near", locale: :en)

    assert_equal ["South Games"], css_select("[data-organizer] h2 a").map(&:text)
    assert_select "[data-near-km]", text: /3\d km away/
    assert_select "[data-organizer-next]", text: /Nearest: South in Setúbal/
    assert_select "[data-chip]", text: /Near me/

    get organizers_path(near: "any", sort: "near", locale: :en)
    assert_equal ["South Games", "North Games"], css_select("[data-organizer] h2 a").map(&:text)
  end

  test "/organizers in every order" do
    EventOrganizer.update_all(listed: false) # rubocop:disable Rails/SkipsModelValidations
    alfa, beta, coast, = organizers("Alfa", "Beta", "Coast", "Delta", countries: ["PT", "ES", nil, "PT"])
    2.times { |i| event_in("Porto", "Alfa #{i}", organizer: alfa, starts: (6 + i).days.from_now) }
    playing = { starts: 1.day.ago, end_time: 3.days.from_now, state: "swiss" }
    3.times { |i| event_in("Porto", "Beta #{i}", organizer: beta, **playing) }
    event_in("Porto", "Coast 1", organizer: coast, starts: 2.days.from_now)

    # At first those with most events, so that nobody opens the list on organizers with none.
    { nil => %w[Beta Alfa Coast Delta], "bogus" => %w[Beta Alfa Coast Delta], "near" => %w[Beta Alfa Coast Delta],
      "events" => %w[Beta Alfa Coast Delta], "name" => %w[Alfa Beta Coast Delta], "next" => %w[Coast Alfa Beta Delta],
      "country" => %w[Alfa Delta Beta Coast] }.each do |sort, names|
      get organizers_path(sort: sort, locale: :en)

      assert_equal names, css_select("[data-organizer] h2 a").map(&:text), sort.inspect
    end
  end

  test "every language has its words, and the browser may ask this site for the place" do
    in_lisbon
    event_in("Lisboa", "Lisboa Cup")
    lists = %i[events_path circuits_path organizers_path]
    %i[en pt es].each do |locale|
      lists.each do |list|
        get public_send(list, near: "50", locale: locale)

        assert_response :success
        assert_no_match(/translation missing/i, response.body)
        assert_select "[data-controller~=near-me] label", text: I18n.t("near.title", locale: locale)
      end
    end
    assert_includes response.headers["Permissions-Policy"], "geolocation=(self)"
  end

  private

  def query_of(href) = Rack::Utils.parse_query(URI(href).query)

  def circuit(name) = Circuit.create!(name: name, event_organizer: event_organizers(:standard_organizer))

  def organizers(*names, countries: [])
    names.each_with_index.map do |name, index|
      user = User.create!(name: name, email_address: "near-#{index}-#{SecureRandom.hex(3)}@example.test",
                          password: "password123", handle: "near-#{index}", country: countries[index])
      EventOrganizer.create!(user: user)
    end
  end
end
