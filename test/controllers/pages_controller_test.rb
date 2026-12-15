# frozen_string_literal: true

require "test_helper"

class PagesControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
  setup do
    @organizer = event_organizers(:standard_organizer)
  end

  # The landing, owner's option A order with the two films (2026-12-14): logo, events with See all events, the
  # pairings (the wheel film beside the four rules and the two figures), the organizers' form, the tour film.
  test "the landing renders without signing in: logo, events, pairings with the wheel, organizers, the tour" do
    get root_path

    assert_response :success
    assert_select "title", text: "#{I18n.t('seo.home_title')} · Grindin Station"
    assert_select "[data-home-brand] .gsl-full[data-controller=logo][aria-label=?]", "Grindin Station", count: 1
    assert_select "[data-home-brand] [data-logo-target=letter]", 7
    assert_select "[data-home-brand] .hc-tagline", text: "The tournament software with fair seats."
    assert_select "[data-home-section]" do |sections|
      assert_equal(%w[events pairings organizers tour], sections.pluck("data-home-section"))
    end
    assert_select "[data-home-section=events] h2", text: "Find your next tournament"
    assert_select "[data-home-section=events] a[data-see-all-events][href=?]", events_path, text: /See all events/
    assert_select "[data-home-section=pairings] h1", text: "No one sitsin seat 4 all day."
    assert_select "[data-home-section=pairings] [data-rule]", 4
    assert_select "[data-home-section=pairings] [data-rule='1']", text: /Points first/
    assert_select "[data-home-section=organizers] [data-waitlist] form[action=?]", waitlist_signups_path
    assert_select "[data-home-section=organizers] details", count: 0
    assert_select "[data-home-card], .hc-spot, .hc-proof, #about .hc-ti", count: 0
    assert_select "[data-attribution]", text: /Wizards of the Coast/
  end

  # Owner, 2026-12-14: the films play on the site without sound, ever.
  test "both films are silent loops that play inline, with a still before they start" do
    get root_path

    { wheel: "home-wheel", tour: "home-tour" }.each do |film, file|
      assert_select "video[data-home-film=#{film}][muted][playsinline][loop][preload=metadata]" \
                    "[poster='/videos/#{file}.jpg']" do
        assert_select "source[src='/videos/#{file}.mp4'][type='video/mp4']"
      end
      assert_select "video[data-home-film=#{film}][controls]", count: 0
      assert Rails.root.join("public/videos/#{file}.mp4").file?, "#{file}.mp4 is shipped"
      assert Rails.root.join("public/videos/#{file}.jpg").file?, "#{file}.jpg is shipped"
    end
    assert_select "video[data-home-film=wheel][aria-label]"
  end

  test "the tour's chapters follow the film: players, organizers, judges, results" do
    get root_path

    assert_select "[data-home-section=tour] [data-chapter]" do |chapters|
      assert_equal(%w[0 16.9 27.9 36.2], chapters.pluck("data-from"))
    end
    assert_select "[data-home-section=tour] [data-chapter]:first-child", text: /Players/
  end

  test "the pairings figures read config/seat_fairness.json: Grindin and a random draw at six rounds" do
    six = JSON.parse(Rails.root.join("config/seat_fairness.json").read).dig("rounds", "6")

    get root_path

    assert_select "[data-figure=fair] b", text: "#{six['fair']['fair_rate']}%"
    assert_select "[data-figure=random] b", text: "#{six['random']['fair_rate']}%"
    assert_select ".hc-figs-note", text: /6 rounds/
  end

  test "the landing shows the next tournaments open for registration as tickets, featured first" do
    later = Tournament.create!(name: "Later Open", event_organizer: @organizer, state: :draft,
                               start_time: 9.days.from_now, end_time: 10.days.from_now)
    star = Tournament.create!(name: "Star Open", event_organizer: @organizer, state: :draft,
                              start_time: 20.days.from_now, end_time: 21.days.from_now)
    later.update_columns(state: Tournament.states[:registration_open]) # rubocop:disable Rails/SkipsModelValidations
    star.update_columns(state: Tournament.states[:registration_open], featured: true) # rubocop:disable Rails/SkipsModelValidations

    get root_path

    expected = PagesController.listed_tournaments.order(featured: :desc, start_time: :asc).limit(3).map(&:slug)
    assert_equal star.slug, expected.first
    assert_includes PagesController.listed_tournaments, later
    assert_select "[data-home-section=events] [data-upcoming-event]" do |tickets|
      assert_equal(expected, tickets.pluck("data-upcoming-event"))
    end
  end

  test "the landing is translated" do
    get root_path(locale: "pt")

    assert_select "h1", text: "Ninguém ficano lugar 4 o dia todo."
    assert_select "[data-home-section=events] h2", text: "Encontra o teu próximo torneio"
  end

  # Owner, 2026-12-14: no note under the wheel film.
  test "the wheel film has no caption under it" do
    get root_path

    assert_select ".hc-film-wheel video", 1
    assert_select ".hc-film-wheel figcaption", 0
  end

  # Owner, 2026-12-14: the organizers' text says the account is free and no longer says players never pay.
  test "the organizers' text offers a free account and leaves out players never pay" do
    get root_path

    assert_select "[data-home-section=organizers] .hc-org-txt p", text: /we open your organizer account for free\./
    assert_select "[data-home-section=organizers]", text: /never pay/, count: 0
  end

  # Owner, 2026-12-14: See our tests belongs in the top band, under the logo, as well as beside the figures.
  test "the landing links to the seat tests from the top band and from the figures" do
    get root_path

    assert_select "[data-home-brand] a[data-tests][href=?]", fairness_path, text: /See our tests/
    assert_select "[data-home-section=pairings] a[data-tests][href=?]", fairness_path, text: "See our tests"
  end

  # Owner, 2026-12-14 (second look): the rules as four cards, then the two figures as bars.
  test "the pairings show the four rules as cards and the two figures as bars sized by the report" do
    six = JSON.parse(Rails.root.join("config/seat_fairness.json").read).dig("rounds", "6")

    get root_path

    assert_select "[data-home-section=pairings] .hc-rules [data-rule]", 4
    assert_select "[data-figure=fair] i[style=?]", "width: #{six['fair']['fair_rate']}%"
    assert_select "[data-figure=random] i[style=?]", "width: #{six['random']['fair_rate']}%"
  end

  # Owner, 2026-12-14 (second look): the tour film across, its chapters under it, each bar filling as it plays.
  test "every tour chapter has a progress bar and its end" do
    get root_path

    assert_select "[data-home-section=tour] [data-chapter]" do |chapters|
      assert_equal %w[16.9 27.9 36.2 43], chapters.pluck("data-to")
    end
    assert_select "[data-home-section=tour] [data-chapter] [data-chapter-bar]", 4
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

  test "with no tournament listed the events part says so and still leads to every event" do
    Tournament.update_all(state: Tournament.states[:finished]) # rubocop:disable Rails/SkipsModelValidations

    get root_path

    assert_select "[data-home-section=events] [data-upcoming-event]", count: 0
    assert_select "[data-home-section=events] [data-no-events]", text: /No tournament is open right now/
    assert_select "[data-home-section=events] a[data-see-all-events][href=?]", events_path
  end

  test "three tickets at most, featured ones first by date; drafts never" do
    featured = Array.new(4) { |index| upcoming(:registration_open, "Star #{index}", (index + 1).days) }
    Tournament.where(id: featured.map(&:id)).update_all(featured: true) # rubocop:disable Rails/SkipsModelValidations
    hidden = upcoming(:draft, "Hidden Star", 1.minute)
    hidden.update_column(:featured, true) # rubocop:disable Rails/SkipsModelValidations
    plain = upcoming(:registration_open, "Plain Cup", 30.seconds)

    get root_path

    assert_select "[data-home-section=events] [data-upcoming-event]" do |tickets|
      assert_equal(featured.first(3).map(&:slug), tickets.pluck("data-upcoming-event"))
    end
    assert_select "[data-upcoming-event='#{featured.first.slug}'] h3 a[href=?]", play_event_path(featured.first.slug),
                  text: "Star 0"
    assert_select "[data-upcoming-event='#{hidden.slug}'], [data-upcoming-event='#{plain.slug}']", count: 0
  end

  test "a ticket with the date to be announced says so" do
    event = upcoming(:registration_open, "Someday Cup", 1.second)
    event.update_columns(featured: true, date_tba: true) # rubocop:disable Rails/SkipsModelValidations

    get root_path

    assert_select "[data-upcoming-event='#{event.slug}'] [data-ticket-date]", text: /TBA|announced/i
  end

  test "a sold-out tournament shows Sold out on the landing's ticket and Join waiting list on the /events row" do
    event = upcoming(:registration_open, "Full Cup", 1.minute)
    event.update!(maximum_participants: 2, waitlist_enabled: true)
    2.times { |index| enrol(event, index) }
    featured = upcoming(:registration_open, "Full Star", 2.minutes)
    featured.update!(maximum_participants: 1, waitlist_enabled: true, featured: true)
    enrol(featured, 9)

    get root_path
    assert_select "[data-home-section=events] [data-upcoming-event='#{featured.slug}'][data-sold-out]" do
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
      assert_select ".sf-brand .gsl-full[aria-label=?]", "Grindin Station"
      assert_select ".sf-soc a[target=_blank][rel=noopener]", 5
      assert_select "a[href=?]", events_path
      assert_select "a[href='mailto:info@cedhpt.com']"
      assert_select "a[data-privacy-link]"
      assert_select "[data-attribution]"
    end
    # Owner, 2026-12-15: the line under the logo ("Fair seats and live tables… Made by cEDH PT.") left the footer.
    assert_no_match "Made by cEDH PT", response.body
  end

  test "a pasted link to the site gets a card: title, description and the landing image" do
    get root_path

    assert_select "meta[property='og:title'][content=?]", "#{I18n.t('seo.home_title')} · Grindin Station"
    assert_select "meta[property='og:image'][content=?]", "http://www.example.com/og.jpg"
    assert_select "meta[name='twitter:card'][content=summary_large_image]"
    assert_predicate Rails.public_path.join("og.jpg"), :exist?
  end
end
