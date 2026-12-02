# frozen_string_literal: true

require "test_helper"

class PagesControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
  setup do
    @organizer = event_organizers(:standard_organizer)
  end

  test "the landing renders without signing in, with the hero copy and Why it is fair" do
    get root_path

    assert_response :success
    assert_select "h1", text: "The grind never stops."
    assert_select ".lp-sub", text: /\AThe tournament software with fair seats\./
    assert_select "title", text: "#{I18n.t('seo.home_title')} · Grindin Station"
    assert_includes response.body, "Built for cEDH and multiplayer games, but open to every format."
    assert_select "[data-seat-board]", count: 0
    assert_select "h2", text: "Seats are weighted, not drawn"
    assert_select ".lp-why li", 4
    assert_select ".lp-why [data-controller=steps] .lp-steps button[data-steps-target=tab]", 4
    assert_select ".lp-why .lp-steps button[aria-pressed=true]", text: "1Points first", count: 1
    assert_select ".lp-mark .gsl-full[data-controller=logo][aria-label=?]", "Grindin Station", count: 1
    assert_select ".lp-mark [data-logo-target=letter]", 7
    assert_select ".lp-hero .lp-eyebrow", count: 0
    assert_select ".lp-why li b", count: 0
    assert_select ".lp-mosaic img", 192
    assert_select "[data-home-filters] form[action=?][method=get] input[name=q]", events_path
    assert_select "[data-attribution]", text: /Wizards of the Coast/
  end

  test "a visitor gets a sign-up row under the upcoming events; a signed-in player does not" do
    get root_path
    assert_select "[data-upcoming] [data-signup-cta] a[href=?]", new_registration_path, text: "Sign up"
    assert_select "[data-organizers-box] h2", text: "Waiting list for organizers"
    assert_select "[data-organizers-box] [data-waitlist]"

    post session_path, params: { session: { email_address: users(:player_one).email_address, password: "password123" } }
    get root_path
    assert_select "[data-signup-cta]", count: 0
  end

  test "the landing is translated" do
    get root_path(locale: "pt")

    assert_select "h1", text: "O grind nunca pára."
  end

  test "the landing links to the seat tests" do
    get root_path

    assert_select ".lp-sub a[data-tests][href=?]", fairness_path, text: "See our tests"
    assert_select ".lp-why a[data-tests]", count: 0
  end

  test "the seat tests page renders config/seat_fairness.json: four round counts, both seatings, translated" do
    report = JSON.parse(Rails.root.join("config/seat_fairness.json").read)
    value = ->(rounds, seating, key) { report.dig("rounds", rounds, seating, key) }

    get fairness_path

    assert_response :success
    assert_equal 2000, report["rounds"].size * report["tournaments_per_rounds"]
    assert_select "h1", text: "Fair seats, measured over 2000 tournaments"
    assert_select "[data-rounds]", 4
    assert_select "[data-rounds='3'] .fr-bar[data-seating=fair][data-row=fair_rate] b",
                  text: format("%.1f %%", value.call("3", "fair", "fair_rate"))
    assert_select "[data-rounds='7'] .fr-bar[data-seating=random][data-row=never_first] b",
                  text: format("%.2f %%", value.call("7", "random", "never_first"))
    assert_select "[data-rounds='5'] .fr-mono",
                  text: value.call("5", "fair", "seat_share").map { |share| format("%.1f", share) }.join(" / ")
    assert_select "a[href=?]", root_path(anchor: "about"), text: "Back to the fair seats"

    get fairness_path(locale: "pt")

    assert_select "h1", text: "Lugares justos, medidos em 2000 torneios"
  end

  test "the published seat report keeps what the page promises about the weighted seats" do
    rounds = JSON.parse(Rails.root.join("config/seat_fairness.json").read)["rounds"]

    rounds.each do |count, block|
      fair, random = block.values_at("fair", "random")

      assert_operator fair["fair_rate"], :>=, 90, "#{count} rounds: under 90 % of players with a fair spread"
      assert_operator fair["fair_rate"], :>, random["fair_rate"] + 50
      assert_operator fair["never_first"], :<=, (count == "3" ? 26 : 1), "#{count} rounds: players without seat 1"
    end
  end

  test "Upcoming filters by format when more than one format is listed" do
    cedh = upcoming(:registration_open, "Cedh Cup", 1.hour)
    legacy = upcoming(:registration_open, "Legacy Cup", 2.hours)
    legacy.update_columns(format: "one_v_one", game_format: "legacy") # rubocop:disable Rails/SkipsModelValidations

    get root_path

    assert_select "[data-upcoming-filter] select[name=play] option[selected]", text: "All formats"
    assert_select "[data-upcoming-filter] option", text: "Legacy"
    assert_select "[data-upcoming-event='#{cedh.slug}']"
    assert_select "[data-upcoming-event='#{legacy.slug}']"

    get root_path(play: "legacy")

    assert_select "[data-upcoming-filter] select[name=play] option[selected]", text: "Legacy"
    assert_select "[data-upcoming-event='#{legacy.slug}']"
    assert_select "[data-upcoming-event='#{cedh.slug}']", count: 0

    legacy.destroy!
    get root_path(play: "legacy")

    assert_select "[data-upcoming-filter]", { count: 0 }, "no filter with a single format"
    assert_select "[data-upcoming-event='#{cedh.slug}']"
  end

  test "upcoming events show Register only while registration is open" do
    open = upcoming(:registration_open, "Soon Open Cup", 1.hour)
    closed = upcoming(:registration_closed, "Soon Closed Cup", 2.hours)

    get root_path

    assert_select "[data-upcoming-event='#{open.slug}']" do
      assert_select "a[href=?]", play_event_path(open.slug), text: "View event"
      assert_select "a[data-register][href=?]", play_event_path(open.slug), text: "Register"
      assert_select ".lp-evr-org", text: /#{@organizer.name}/
    end
    assert_select "[data-upcoming-event='#{closed.slug}']" do
      assert_select "a", text: "View event"
      assert_select "a[data-register]", count: 0
    end
  end

  test "a signed-in player sees Registered, not Register, on the events they are in (landing and /events)" do
    mine = upcoming(:registration_open, "Soon Mine Cup", 1.hour)
    queued = upcoming(:registration_open, "Soon Queue Cup", 2.hours)
    other = upcoming(:registration_open, "Soon Other Cup", 3.hours)
    mine.event_participants.create!(player: players(:player_one), accepted_terms: true)
    queued.event_participants.create!(player: players(:player_one), waitlisted: true, accepted_terms: true)
    post session_path, params: { session: { email_address: users(:player_one).email_address, password: "password123" } }

    [root_path, events_path, events_path(view: "list")].each do |path|
      get path

      assert_select "[data-upcoming-event='#{mine.slug}']" do
        assert_select "a[data-register]", count: 0
        assert_select "[data-registered]", text: "Registered"
      end
      assert_select "[data-upcoming-event='#{queued.slug}'] [data-registered][data-waitlisted]",
                    text: "On the waiting list"
      assert_select "[data-upcoming-event='#{other.slug}'] a[data-register]", text: "Register"
    end
  end

  test "a running tournament stays listed with its state chip and no Register; a finished one is gone" do
    live = upcoming(:swiss, "Live Cup", -2.hours)
    finished = upcoming(:finished, "Done Cup", -3.hours)
    Tournament.where.not(id: [live.id, finished.id]).update_all(start_time: 1.year.from_now) # rubocop:disable Rails/SkipsModelValidations

    get root_path

    assert_select "[data-upcoming-event]:first-child[data-upcoming-event='#{live.slug}']" do
      assert_select ".lp-evr-state", text: /Swiss round/
      assert_select "a[data-register]", count: 0
    end
    assert_select "[data-upcoming-event='#{finished.slug}']", count: 0
  end

  test "a running tournament's chip names the latest published round, not the rounds created" do
    live = upcoming(:swiss, "Live Cup", -2.hours)
    live.rounds.create!(type: SwissRound, number: 1).update!(published: true)
    live.rounds.create!(type: SwissRound, number: 2)

    get root_path

    assert_select "[data-upcoming-event='#{live.slug}'] .lp-evr-state", text: "Swiss round 1"
  end

  test "the open-for-registration count covers every listed event, not only the six shown" do
    7.times { |index| upcoming(:registration_open, "Open #{index}", (index + 1).minutes) }
    expected = PagesController.listed_tournaments.registration_open.count

    get root_path

    assert_operator expected, :>, 6
    assert_select ".lp-upc-hd span", text: /#{expected} open for registration/
  end

  test "a cover is shown as a resized variant behind its row" do
    event = upcoming(:registration_open, "Cover Cup", 1.minute)
    event.cover.attach(io: Rails.root.join("test/fixtures/files/cover1.jpg").open, filename: "cover1.jpg",
                       content_type: "image/jpeg")

    get root_path

    assert_select "[data-upcoming-event='#{event.slug}'] .lp-evr-ban[style*='/rails/active_storage/representations/']"
  end

  test "draft, canceled and past events are not listed; soonest first, at most six" do
    draft = upcoming(:draft, "Hidden Draft Cup", 1.minute)
    canceled = upcoming(:canceled, "Hidden Canceled Cup", 1.minute)
    past = upcoming(:registration_open, "Past Cup", -2.days)
    soonest = upcoming(:registration_open, "Soonest Cup", 5.minutes)

    get root_path

    assert_select "[data-upcoming-event]", 6
    assert_select "[data-upcoming-event]:first-child", text: /Soonest Cup/
    [draft, canceled, past].each { |event| assert_select "[data-upcoming-event='#{event.slug}']", count: 0 }
    assert_select "[data-upcoming-event='#{soonest.slug}']"
  end

  test "the Featured section is absent while nothing is featured" do
    upcoming(:registration_open, "Plain Cup", 1.hour)

    get root_path

    assert_select "[data-featured]", count: 0
    assert_select "[data-featured-event]", count: 0
  end

  test "up to nine featured tournaments sit on a rail above Upcoming as art tickets and stay in the Upcoming list" do
    featured = Array.new(10) { |index| upcoming(:registration_open, "Star #{index}", (index + 1).minutes) }
    Tournament.where(id: featured.map(&:id)).update_all(featured: true) # rubocop:disable Rails/SkipsModelValidations
    hidden = upcoming(:draft, "Hidden Star", 1.minute)
    hidden.update_column(:featured, true) # rubocop:disable Rails/SkipsModelValidations
    plain = upcoming(:registration_open, "Plain Cup", 30.seconds)

    get root_path

    assert_select "section.lp-feat[data-featured] ~ section[data-upcoming]"
    assert_select "[data-featured] h2", text: "Featured events"
    assert_select "[data-featured] [data-rail-target=prev], [data-featured] [data-rail-target=next]", 2
    assert_select "[data-featured-event]", 9
    assert_select "[data-featured-event]:first-child[data-featured-event='#{featured.first.slug}']" do
      assert_select ".lp-ft-stub b", text: l_day(featured.first)
      assert_select "a[data-register][href=?]", play_event_path(featured.first.slug), text: "Register"
      assert_select ".lp-evr-org", text: /#{@organizer.name}/
      # The cover sits whole on top with nothing over it; the body is name, organizer and enrolled; the format
      # line sits in the details underneath; the actions sit outside the box.
      assert_select "article.lp-ft > a > img.lp-ft-cover"
      assert_select "article.lp-ft a[data-register]", count: 0
      assert_select "> .lp-ft-acts a[data-register]"
      assert_select "[data-ft-more] p", text: /Commander/
    end
    assert_select "[data-featured][data-controller~=featflow] [data-featflow-target=track]"
    assert_select "[data-featured-event='#{featured.last.slug}']", count: 0
    assert_select "[data-featured-event='#{hidden.slug}']", count: 0
    assert_select "[data-upcoming] [data-upcoming-event='#{plain.slug}']"
    # Upcoming is the next six by date, featured or not.
    featured.first(5).each { |event| assert_select "[data-upcoming] [data-upcoming-event='#{event.slug}']" }
    assert_select "[data-upcoming-event]", 6
  end

  test "a sold-out tournament shows the Sold out line and Join waiting list, on both tickets" do
    event = upcoming(:registration_open, "Full Cup", 1.minute)
    event.update!(maximum_participants: 2, waitlist_enabled: true)
    2.times { |index| enrol(event, index) }
    featured = upcoming(:registration_open, "Full Star", 2.minutes)
    featured.update!(maximum_participants: 1, waitlist_enabled: true, featured: true)
    enrol(featured, 9)

    get root_path

    [["[data-upcoming-event='#{event.slug}']", event], ["[data-featured-event='#{featured.slug}']", featured]]
      .each do |selector, tournament|
        assert_select "#{selector}[data-sold-out]" do
          assert_select ".lp-evr-state[data-state-line=sold_out]", text: "Sold out"
          assert_select ".lp-evr-state", text: "Registration open", count: 0
          assert_select "a[data-register][href=?]", play_event_path(tournament.slug), text: "Join waiting list"
        end
      end
    # The featured ticket carries no state colour: the Sold out tag says it.
    assert_select "[data-featured-event='#{featured.slug}'] > article[class='lp-ft']"

    get root_path(locale: "es")
    assert_select "[data-upcoming-event='#{event.slug}'] .lp-evr-state", text: "Agotado"
  end

  test "a sold-out tournament without a waiting list shows Sold out and no Register" do
    event = upcoming(:registration_open, "Shut Cup", 1.minute)
    event.update!(maximum_participants: 1)
    enrol(event, 0)

    get root_path

    assert_select "[data-upcoming-event='#{event.slug}']" do
      assert_select ".lp-evr-state", text: "Sold out"
      assert_select "a[data-register]", count: 0
    end
  end

  private

  def l_day(event)
    I18n.l(event.start_time, format: "%d")
  end

  def enrol(event, index)
    user = User.create!(name: "Player #{event.slug} #{index}", password: "password123",
                        email_address: "p#{index}-#{SecureRandom.hex(3)}@example.com")
    event.event_participants.create!(player: user.player, accepted_terms: true)
  end

  def upcoming(state, name, from_now)
    event = Tournament.create!(name: name, event_organizer: @organizer, state: :draft,
                               start_time: from_now.from_now, end_time: (from_now + 1.day).from_now)
    event.update_column(:state, state) # rubocop:disable Rails/SkipsModelValidations
    event
  end

  test "the landing ends with the site footer: brand, social links, link columns and the fan-content notice" do
    get root_path

    assert_select "footer[data-site-footer]" do
      assert_select ".sf-brand .gsl-full[aria-label=?]", "Grindin Station"
      assert_select ".sf-soc a[target=_blank][rel=noopener]", 5
      assert_select "a[href=?]", events_path
      assert_select "a[href='mailto:info@cedhpt.com']"
      assert_select "a[data-privacy-link]"
      assert_select "[data-attribution]"
    end
  end

  test "a pasted link to the site gets a card: title, description and the landing image" do
    get root_path

    assert_select "meta[property='og:title'][content=?]", "#{I18n.t('seo.home_title')} · Grindin Station"
    assert_select "meta[property='og:image'][content=?]", "http://www.example.com/og.jpg"
    assert_select "meta[name='twitter:card'][content=summary_large_image]"
    assert_predicate Rails.public_path.join("og.jpg"), :exist?
  end
end
