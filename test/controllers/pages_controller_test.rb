# frozen_string_literal: true

require "test_helper"

class PagesControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
  setup do
    @organizer = event_organizers(:standard_organizer)
  end

  # The landing, owner's option C (2026-12-08): logo on top, the claim, the seat proof, the four rules, three cards.
  test "the landing renders without signing in: logo, claim, seat proof, the four rules and the cards" do
    get root_path

    assert_response :success
    assert_select "title", text: "#{I18n.t('seo.home_title')} · Grindin Station"
    assert_select "[data-home-brand] .gsl-full[data-controller=logo][aria-label=?]", "Grindin Station", count: 1
    assert_select "[data-home-brand] [data-logo-target=letter]", 7
    assert_select "[data-home-brand] .hc-tagline", text: "The tournament software with fair seats."
    assert_select "h1", text: "No one sitsin seat 4 all day."
    # Tests run with every module on; with 1v1 paused the line says cEDH (launch_phase_test).
    assert_select ".hc-lead", text: "Grindin Station is the tournament software that weighs every seat. " \
                                    "Tested on 2\u00A0000 tournaments, live on every phone."
    assert_select ".hc-proof", text: /Tested, not promised/, count: 0
    assert_select "#about .hc-ti", 4
    assert_select "#about .hc-ti[data-step='1'] h3", text: "Points first"
    assert_select "[data-home-card]", 3
    assert_select "[data-organizers-box] summary", text: /Join the organizers' list\./
    assert_select "[data-organizers-box]", text: /Players never pay/, count: 0
    assert_select "[data-organizers-box] [data-waitlist] form[action=?]", waitlist_signups_path
    assert_select "[data-home-tour], video, iframe", count: 0
    assert_select "[data-attribution]", text: /Wizards of the Coast/
  end

  test "the seat proof reads config/seat_fairness.json: six rounds on top, every round count for both seatings" do
    report = JSON.parse(Rails.root.join("config/seat_fairness.json").read)
    six = report.dig("rounds", "6")

    get root_path

    assert_select ".hc-big [data-seat-proof-target=big][data-fair=?][data-random=?]",
                  six["fair"]["fair_rate"].to_s, six["random"]["fair_rate"].to_s, text: six["fair"]["fair_rate"].to_s
    assert_select ".hc-proof h2", text: "of players get a fair spread of seats over 6 rounds."
    assert_select "[data-seat-row]", report["rounds"].size
    report["rounds"].each do |count, block|
      assert_select "[data-seat-row='#{count}'] b[data-fair=?][data-random=?]",
                    "#{block['fair']['fair_rate']}%", "#{block['random']['fair_rate']}%"
    end
    assert_select "[data-seat-proof-target=mode]", 2
  end

  test "the landing is translated" do
    get root_path(locale: "pt")

    assert_select "h1", text: "Ninguém ficano lugar 4 o dia todo."
    assert_select "[data-organizers-box] summary strong", text: "Tens uma loja ou uma liga?"
  end

  test "the landing links to the seat tests" do
    get root_path

    assert_select ".hc-proof a[data-tests][href=?]", fairness_path, text: "See our tests"
  end

  test "the seat tests page renders config/seat_fairness.json: four round counts, both seatings, translated" do
    report = JSON.parse(Rails.root.join("config/seat_fairness.json").read)
    value = ->(rounds, seating, key) { report.dig("rounds", rounds, seating, key) }

    get fairness_path

    assert_response :success
    assert_equal 2000, report["rounds"].size * report["tournaments_per_rounds"]
    assert_select "h1", text: "Fair seats, measured over 2000 tournaments"
    assert_select "video", 0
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

  test "upcoming events show Register only while registration is open (/events)" do
    open = upcoming(:registration_open, "Soon Open Cup", 1.hour)
    closed = upcoming(:registration_closed, "Soon Closed Cup", 2.hours)

    get events_path(view: "list")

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

  test "a signed-in player sees Registered, not Register, on the events they are in (/events)" do
    mine = upcoming(:registration_open, "Soon Mine Cup", 1.hour)
    queued = upcoming(:registration_open, "Soon Queue Cup", 2.hours)
    other = upcoming(:registration_open, "Soon Other Cup", 3.hours)
    mine.event_participants.create!(player: players(:player_one), accepted_terms: true)
    queued.event_participants.create!(player: players(:player_one), waitlisted: true, accepted_terms: true)
    post session_path, params: { session: { email_address: users(:player_one).email_address, password: "password123" } }

    [events_path, events_path(view: "list")].each do |path|
      get path

      assert_select "[data-upcoming-event='#{mine.slug}']" do
        assert_select "a[data-register]", count: 0
        assert_select "[data-registered]", text: "Registered"
      end
      assert_select "[data-upcoming-event='#{queued.slug}'] [data-registered][data-waitlisted]",
                    text: "On the waiting list"
    end
    # The grid's C1 ticket names an open registration instead of a Register button (owner, 2026-12-13); the list
    # rows keep theirs.
    assert_select "[data-upcoming-event='#{other.slug}'] a[data-register]", text: "Register"
    get events_path(view: "grid")
    assert_select "[data-upcoming-event='#{other.slug}'] [data-state-line=registration_open]", text: "Registration open"
  end

  test "a running tournament stays listed with its state chip and no Register; a finished one is gone" do
    live = upcoming(:swiss, "Live Cup", -2.hours)
    finished = upcoming(:finished, "Done Cup", -3.hours)
    Tournament.where.not(id: [live.id, finished.id]).update_all(start_time: 1.year.from_now) # rubocop:disable Rails/SkipsModelValidations

    get events_path(view: "list")

    assert_select "[data-upcoming-event='#{live.slug}']" do
      assert_select ".lp-evr-state", text: /Swiss round/
      assert_select "a[data-register]", count: 0
    end
    assert_select "[data-upcoming-event='#{finished.slug}']", count: 0
  end

  test "a running tournament's chip names the latest published round, not the rounds created" do
    live = upcoming(:swiss, "Live Cup", -2.hours)
    live.rounds.create!(type: SwissRound, number: 1).update!(published: true)
    live.rounds.create!(type: SwissRound, number: 2)

    get events_path(view: "list")

    assert_select "[data-upcoming-event='#{live.slug}'] .lp-evr-state", text: "Swiss round 1"
  end

  test "a cover is shown as a resized variant behind its row" do
    event = upcoming(:registration_open, "Cover Cup", 1.minute)
    event.cover.attach(io: Rails.root.join("test/fixtures/files/cover1.jpg").open, filename: "cover1.jpg",
                       content_type: "image/jpeg")

    get events_path(view: "grid")

    assert_select "[data-upcoming-event='#{event.slug}'] .lp-evr-ban[style*='/rails/active_storage/representations/']"
  end

  test "the spotlight is absent while nothing is featured; the claim stays" do
    upcoming(:registration_open, "Plain Cup", 1.hour)

    get root_path

    assert_select "[data-featured]", count: 0
    assert_select "[data-featured-event]", count: 0
    assert_select ".hc-spot-solo h1"
  end

  test "up to nine featured tournaments take turns in the spotlight, the first shown, with a countdown" do
    featured = Array.new(10) { |index| upcoming(:registration_open, "Star #{index}", (index + 1).days) }
    Tournament.where(id: featured.map(&:id)).update_all(featured: true) # rubocop:disable Rails/SkipsModelValidations
    hidden = upcoming(:draft, "Hidden Star", 1.minute)
    hidden.update_column(:featured, true) # rubocop:disable Rails/SkipsModelValidations
    plain = upcoming(:registration_open, "Plain Cup", 30.seconds)

    get root_path

    assert_select "[data-featured][data-controller]", count: 0
    assert_select ".hc-spot[data-controller=spotlight]"
    assert_select "[data-featured-event]", 9
    assert_select "[data-featured-event][hidden]", 8
    assert_select "[data-featured-event='#{featured.first.slug}']:not([hidden])" do
      assert_select "h3 a[href=?]", play_event_path(featured.first.slug), text: "Star 0"
      assert_select "[data-countdown] [data-unit=days]", text: "00"
      assert_select "a[data-register][href=?]", play_event_path(featured.first.slug), text: "Register"
      assert_select "a[href=?]", play_event_path(featured.first.slug), text: "View event"
      assert_select ".hc-live-m", text: /Commander/
    end
    assert_select "[data-featured-event='#{featured.first.slug}'][data-starts=?]", featured.first.start_time.to_i.to_s
    assert_select ".hc-thumbs button[data-spotlight-target=thumb]", 9
    assert_select "[data-spotlight-target=backdrop]", 9
    assert_select "[data-featured] a[data-see-all-events][href=?]", events_path, text: "See all events"
    assert_select "[data-featured-event='#{featured.last.slug}']", count: 0
    assert_select "[data-featured-event='#{hidden.slug}']", count: 0
    assert_select "[data-featured-event='#{plain.slug}']", count: 0
    assert_select "[data-upcoming-event]", count: 0
  end

  test "a featured event with the date to be announced says so instead of counting down" do
    event = upcoming(:registration_open, "Someday Cup", 3.days)
    event.update_columns(featured: true, date_tba: true) # rubocop:disable Rails/SkipsModelValidations

    get root_path

    assert_select "[data-featured-event='#{event.slug}'][data-starts='']"
    assert_select "[data-featured-event='#{event.slug}'] [data-date-tba]", text: "Date to be announced"
    assert_select "[data-featured-event='#{event.slug}'] [data-unit]", count: 0
  end

  test "a sold-out tournament shows the Sold out line and Join waiting list, on both tickets" do
    event = upcoming(:registration_open, "Full Cup", 1.minute)
    event.update!(maximum_participants: 2, waitlist_enabled: true)
    2.times { |index| enrol(event, index) }
    featured = upcoming(:registration_open, "Full Star", 2.minutes)
    featured.update!(maximum_participants: 1, waitlist_enabled: true, featured: true)
    enrol(featured, 9)

    [[root_path, "[data-featured-event='#{featured.slug}']", featured],
     [events_path(view: "list"), "[data-upcoming-event='#{event.slug}']", event]].each do |path, selector, tournament|
      get path

      assert_select "#{selector}[data-sold-out]" do
        assert_select ".lp-evr-state[data-state-line=sold_out]", text: "Sold out"
        assert_select ".lp-evr-state", text: "Registration open", count: 0
        assert_select "a[data-register][href=?]", play_event_path(tournament.slug), text: "Join waiting list"
      end
    end

    get events_path(view: "list", locale: "es")
    assert_select "[data-upcoming-event='#{event.slug}'] .lp-evr-state", text: "Agotado"
  end

  test "a sold-out tournament without a waiting list shows Sold out and no Register" do
    event = upcoming(:registration_open, "Shut Cup", 1.minute)
    event.update!(maximum_participants: 1)
    enrol(event, 0)

    get events_path(view: "list")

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
