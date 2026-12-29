# frozen_string_literal: true

require "test_helper"

class PagesControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
  setup do
    @organizer = event_organizers(:standard_organizer)
  end

  # The landing: the logo with the name under it, one line to every event (no tickets), the
  # tour film right under it, the organizers' form, and the pairings (four rules and the seat figures, no film) last.
  test "the landing renders without signing in: logo, the way to the events, the tour, organizers, pairings" do
    get root_path

    assert_response :success
    assert_select "title", text: "Grindin Station · #{I18n.t('seo.home_title')}"
    assert_select "[data-home-brand] .gsl[aria-label=?]", "Grindin Station", count: 1 do
      assert_select "svg.gsm + .gsl-name", text: "grindinstation.gg"
    end
    assert_select "[data-home-brand] .hc-tagline", text: "The tournament software with fair seats."
    assert_select "[data-home-brand] [data-home-focus]", text: "Built for multiplayer with a focus on cEDH"
    assert_select "[data-home-section]" do |sections|
      assert_equal(%w[events tour stream_kit organizers pairings], sections.pluck("data-home-section"))
    end
    assert_select "[data-home-section=events] h2", text: "Events"
    assert_select "[data-home-section=events] a[data-see-all-events][href=?]", events_path, text: /See all events/
    assert_select "[data-home-section=events] a[data-home-discord][href=?][target=_blank][rel=noopener]",
                  SeoHelper::DISCORD, text: "Join our Discord"
    assert_select "[data-home-section=events] [data-upcoming-event]", count: 0
    assert_select "[data-home-section=pairings] h1", text: "No one sitsin seat 4 all day."
    assert_select "[data-home-section=pairings] [data-rule]", 4
    assert_select "[data-home-section=pairings] [data-rule='1']", text: /Points first/
    assert_select "[data-home-section=organizers] [data-waitlist] form[action=?]", waitlist_signups_path
    assert_select "[data-home-section=organizers] details", count: 0
    assert_select "[data-home-card], .hc-spot, .hc-proof, #about .hc-ti", count: 0
    assert_select "[data-attribution]", text: /Wizards of the Coast/
  end

  # The films play on the site without sound, ever.
  test "the tour's and the Stream Kit's films: silent loops that play inline, with a still before they start" do
    get root_path

    assert_select "video", 2
    { "tour" => "home-tour-6", "stream_kit" => "stream-kit-1" }.each do |film, file|
      assert_select "video[data-home-film=#{film}][muted][playsinline][loop][preload=metadata][aria-label]" \
                    "[poster='/videos/#{file}.jpg']" do
        assert_select "source[src='/videos/#{file}.mp4'][type='video/mp4']"
      end
      assert Rails.public_path.join("videos/#{file}.mp4").file?, "the #{film} film is shipped"
      assert Rails.public_path.join("videos/#{file}.jpg").file?, "the #{film} still is shipped"
    end
    assert_select "video[controls]", count: 0
  end

  # The Stream Kit on the landing, only while its module is on.
  test "until the kit is out its part says it is available soon, with no button, to everybody" do
    Features.settings = Features.settings.merge(stream_kit_open: false)
    %w[en pt es].each do |locale|
      get root_path(locale: locale)

      assert_select "[data-home-section=stream_kit] [data-kit-soon]",
                    text: I18n.t("stream_kit.site.soon", locale: locale), count: 1
      assert_select "a[data-kit-link]", count: 0
    end
  ensure
    Features.settings = nil
  end

  test "the Stream Kit's part leads a visitor to the organizers' form and an organizer to the kit" do
    %w[en pt es].each do |locale|
      get root_path(locale: locale)
      assert_select "[data-home-section=stream_kit] a[data-kit-link][href='#organizers']"
      assert_no_match(/translation[ _]missing/i, response.body)
    end

    user = users(:organizer_user).tap { |one| one.update!(password: "password123") }
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    get root_path(locale: "en")
    assert_select "[data-home-section=stream_kit] a[data-kit-link][href=?]", organizer_stream_kit_path(locale: "en")

    user.event_organizer.update!(suspended_at: Time.current)
    get root_path
    assert_select "[data-home-section=stream_kit]", 1
    assert_select "a[data-kit-link]", count: 0

    Features.settings = Features.settings.merge(stream_kit: false)
    get root_path
    assert_select "[data-home-section=stream_kit], video[data-home-film=stream_kit]", count: 0
  ensure
    Features.settings = nil
  end

  test "the tour's chapters follow the film: the site, players, organizers, judges, results" do
    get root_path

    assert_select "[data-home-section=tour] [data-chapter]" do |chapters|
      assert_equal(%w[0 31.7 46 62 70.3], chapters.pluck("data-from"))
    end
    assert_select "[data-home-section=tour] [data-chapter]:first-child", text: /The site/
  end

  # One line each; the full rule on rematches is on /fairness, so nothing said before is lost.
  test "the landing's texts are one line each and the seat tests page keeps the full rule on rematches" do
    get root_path

    assert_select "[data-home-section=events] p, [data-home-section=tour] .hc-eyebrow", count: 0
    assert_select "[data-home-section=tour] h2", text: "Take a tour"
    assert_select "[data-chapter=site] .hc-ch-text", text: "Events, organizers, circuits, Road to Euro."
    assert_select "[data-rule='3'] span:last-child", text: "Seat 1 goes to whoever has had it least."

    get fairness_path
    assert_select "[data-pairing-rules] dd",
                  text: /avoid pairing you with the same person twice.*not always possible/
  end

  # What is said is what the code does. Only tournaments: a league's rule is on its own page (2026-12-28).
  test "how a tournament's pairings and seats work, in the three languages, with nothing about leagues" do
    { "en" => "had it least", "pt" => "teve menos vezes", "es" => "ha tenido menos veces" }.each do |locale, least|
      get fairness_path(locale: locale)
      assert_select "[data-pairing-rules] dt", 5
      assert_select "[data-pairing-rules] dd", { text: /#{least}/, count: 1 }
      assert_select "[data-pairing-rules]", { text: /league|liga/i, count: 0 }
    end
  end

  # Whoever runs small tournaments would ask; one line at the foot, no table.
  test "the seat tests sum up the smaller tournaments in one line, from the report, in the three languages" do
    small = JSON.parse(Rails.root.join("config/seat_fairness.json").read).fetch("small")
    { "en" => ["8 to 39", "under 24", "52.9%", "61.1%"], "pt" => ["8 a 39", "abaixo de 24", "52,9%", "61,1%"],
      "es" => ["8 a 39", "por debajo de 24", "52,9%", "61,1%"] }
      .each do |locale, words|
        get fairness_path(locale: locale)
        assert_select "[data-rounds='7'] ~ p[data-small-tournaments]", 1
        words.each { |word| assert_select "[data-small-tournaments]", text: /#{Regexp.escape(word)}/ }
      end
    assert_select "[data-fairness] table", 4
    assert_equal Grindin::SeatReport::SMALL.map(&:minmax), small["fields"].pluck("players")
    assert_equal 500, small["tournaments"]
    small["fields"].each do |field|
      assert_operator field["fair"]["fair_rate"], :>, field["random"]["fair_rate"] * 3
    end
  end

  test "the pairings figures read config/seat_fairness.json: Grindin and a random draw at six rounds" do
    six = JSON.parse(Rails.root.join("config/seat_fairness.json").read).dig("rounds", "6")

    get root_path

    assert_select "[data-figure=fair] b", text: "#{six['fair']['fair_rate']}%"
    assert_select "[data-figure=random] b", text: "#{six['random']['fair_rate']}%"
    assert_select ".hc-figs-note", text: /6 rounds/
    assert_equal 500, six["fair"]["tournaments"]
    assert_select ".hc-figs-note", text: /\b500 test tournaments/
  end

  test "the landing is translated" do
    get root_path(locale: "pt")

    assert_select "h1", text: "Ninguém ficano lugar 4 o dia todo."
    assert_select "[data-home-section=tour] h2", text: "Visita guiada"
    assert_select "[data-home-section=events] h2", text: "Eventos"
  end

  # The organizers' text says the account is free and no longer says players never pay.
  test "the organizers' text offers a free account and leaves out players never pay" do
    get root_path

    assert_select "[data-home-section=organizers] .hc-org-txt p", 1
    assert_select "[data-home-section=organizers] .hc-org-txt p",
                  text: "Free. Tell us about your events and we will get in touch."
    assert_select "[data-home-section=organizers]", text: /never pay/, count: 0
  end

  # See our tests belongs in the top band, under the logo, as well as beside the figures.
  test "the landing links to the seat tests from the top band and from the figures" do
    get root_path

    assert_select "[data-home-brand] a[data-tests][href=?]", fairness_path, text: /See our tests/
    assert_select "[data-home-section=pairings] a[data-tests][href=?]", fairness_path, text: "See our tests"
  end

  test "the pairings show the four rules as plain lines, with no numbers, beside the two figures" do
    get root_path

    assert_select "[data-home-section=pairings] .hc-rules [data-rule]" do |rules|
      titles = rules.map { |rule| rule.at_css("b").text }
      assert_equal ["Points first", "No rematches", "Seats by history", "Ties from the seed"], titles
      assert_no_match(/\b0[1-4]\b/, rules.map(&:text).join(" "))
    end
    assert_select "[data-home-section=pairings] [data-figure]", 2
    assert_select "[data-home-section=pairings]", { text: /How Grindin fixes it/, count: 0 }
  end

  # Drawn hidden: film_full_controller shows it where the browser can fill the screen.
  test "the tour film has a full screen button of its own, hidden until the script says it works" do
    get root_path

    assert_select "figure[data-controller=film-full] button[data-film-full-target=button][hidden]", 1 do
      assert_select "span", text: "Full screen"
      assert_select "span", text: "Close"
    end
  end

  # Each chapter's bar fills as the film plays.
  test "every tour chapter has a progress bar and its end" do
    get root_path

    assert_select "[data-home-section=tour] [data-chapter]" do |chapters|
      assert_equal %w[31.7 46 62 70.3 77], chapters.pluck("data-to")
    end
    assert_select "[data-home-section=tour] [data-chapter] [data-chapter-bar]", 5
  end

  test "the seat tests page renders config/seat_fairness.json: four round counts, both seatings, translated" do
    report = JSON.parse(Rails.root.join("config/seat_fairness.json").read)
    value = ->(rounds, seating, key) { report.dig("rounds", rounds, seating, key) }

    get fairness_path

    assert_response :success
    assert_equal 2000, report["rounds"].size * report["tournaments_per_rounds"]
    assert_select "h1", text: "Fair seats, measured over 4500 tournaments"
    assert_select "video", 0
    assert_select "[data-rounds]", 4
    assert_select "[data-rounds='3'] .fr-bar[data-seating=fair][data-row=fair_rate] b",
                  text: format("%.1f%%", value.call("3", "fair", "fair_rate"))
    assert_select "[data-rounds='7'] .fr-bar[data-seating=random][data-row=never_first] b",
                  text: format("%.2f%%", value.call("7", "random", "never_first"))
    assert_select "[data-rounds='5'] .fr-mono", text: value.call("5", "fair", "worst_example").join("·")
    assert_select "a[href=?]", root_path(anchor: "proof"), text: "Back"
    # Only the essential, no note on how the tests ran.
    assert_select ".fr-note", 1
    assert_select "[data-rounds='3'] .fr-note", text: "With 3 rounds, about 1 in 4 players always goes without seat 1."
    assert_select "[data-fairness]", { text: /generated on|database/, count: 0 }

    get fairness_path(locale: "pt")

    assert_select "h1", text: "Lugares justos, medidos em 4500 torneios"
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
      assert_select "a[data-row-hit][href=?]", play_event_path(open.slug)
      assert_select "a[data-register][href=?]", play_event_path(open.slug), text: "Register"
      assert_select ".lp-evr-org", text: /#{@organizer.name}/
    end
    assert_select "[data-upcoming-event='#{closed.slug}']" do
      assert_select "a[data-row-hit][href=?]", play_event_path(closed.slug)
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
    # The grid's C1 ticket names an open registration instead of a Register button (2026-12-13); the list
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

  test "a ticket with the date to be announced says so" do
    event = upcoming(:registration_open, "Someday Cup", 1.second)
    event.update_columns(date_tba: true) # rubocop:disable Rails/SkipsModelValidations

    get events_path(view: "grid")

    assert_select "[data-upcoming-event='#{event.slug}'] [data-ticket-date]", text: /TBA|announced/i
  end

  test "a sold-out tournament shows Sold out on its ticket and Join waiting list on its row" do
    event = upcoming(:registration_open, "Full Cup", 1.minute)
    event.update!(maximum_participants: 2, waitlist_enabled: true)
    2.times { |index| enrol(event, index) }
    featured = upcoming(:registration_open, "Full Star", 2.minutes)
    featured.update!(maximum_participants: 1, waitlist_enabled: true)
    enrol(featured, 9)

    get events_path(view: "grid")
    assert_select "[data-upcoming-event='#{featured.slug}'][data-sold-out]" do
      assert_select "[data-state-line=sold_out]", text: "Sold out"
    end

    get events_path(view: "list")
    assert_select "[data-upcoming-event='#{event.slug}'][data-sold-out]" do
      assert_select ".lp-evr-state[data-state-line=sold_out]", text: "Sold out"
      assert_select ".lp-evr-state", text: "Registration open", count: 0
      assert_select "a[data-register][href=?]", play_event_path(event.slug), text: "Join waiting list"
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
      assert_select ".sf-brand .gsl[aria-label=?]", "Grindin Station"
      assert_select ".sf-soc a[target=_blank][rel=noopener]", 5
      assert_select "a[href=?]", events_path
      assert_select "a[href='mailto:contact@grindinstation.gg']"
      assert_select "a[data-privacy-link]"
      assert_select "[data-attribution]"
    end
    # The line under the logo ("Fair seats and live tables… Made by cEDH PT.") left the footer.
    assert_no_match "Made by cEDH PT", response.body
  end

  test "a pasted link to the site gets a card: title, description and the landing image" do
    get root_path

    assert_select "meta[property='og:title'][content=?]", "Grindin Station · #{I18n.t('seo.home_title')}"
    assert_select "meta[property='og:image'][content=?]", "http://www.example.com#{SocialCardHelper::SITE_PICTURE}"
    assert_select "meta[name='twitter:card'][content=summary_large_image]"
    assert_predicate Rails.public_path.join("og.jpg"), :exist?
  end
end
