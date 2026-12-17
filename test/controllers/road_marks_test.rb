# frozen_string_literal: true

require "test_helper"

# The Road to Euro's mark where people already look (owner, 2026-12-16; spec "Elsewhere on the site"): the logo and
# ×N in a listed qualifier's ticket date, a card at the top of its own page's side column, and a stat first in its
# organizer's figures. Nothing for a tournament that is not a listed qualifier, nor with the module off.
class RoadMarksTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
  setup do
    @organizer = event_organizers(:standard_organizer)
    @organizer.user.update_columns(handle: "road-org") if @organizer.user.handle.blank? # rubocop:disable Rails/SkipsModelValidations
    @qualifier = tournament("Lisbon Qualifier", days: 5, tickets: 2)
    @plain = tournament("Plain Cup", days: 6)
  end

  teardown { Features.settings = nil }

  def tournament(name, days:, tickets: nil, state: :registration_open)
    event = TournamentBuilder.build(players: 4, organizer: @organizer, state: state)
    start = days.days.from_now
    event.update_columns(name: name, slug: name.parameterize, road_ticket_count: tickets, start_time: start, # rubocop:disable Rails/SkipsModelValidations
                         end_time: start + 8.hours)
    event.reload
  end

  def finish(event)
    event.update_columns(state: Tournament.states.fetch("finished")) # rubocop:disable Rails/SkipsModelValidations
    event.event_participants.order(:id).each_with_index do |entry, i|
      entry.update_column(:final_position, i + 1) # rubocop:disable Rails/SkipsModelValidations
    end
    event.reload
  end

  def ticket(event) = "article.lp-evr[data-upcoming-event='#{event.slug}']"

  # An event's ticket can show twice on a page (/events: in Upcoming and in Tournaments): every copy is checked.
  def tickets(event) = css_select(ticket(event)).tap { |found| assert_not_empty found }

  # The mark on the cover, the date as today (its icon and its text, nothing else).
  def assert_marked(event, count)
    tickets(event).each do |card|
      marks = card.css(".lp-evr-cov > span.rd-x.rd-x-cov[data-road-mark]")
      assert_equal 1, marks.size
      assert_mark_reads marks.first, count
      assert_equal 2, card.at_css("[data-ticket-date]").element_children.size
    end
  end

  def assert_mark_reads(mark, count)
    # The logo beside ×N in one capsule (owner's option C, 2026-12-17): 22 px wide, its height kept.
    assert_equal 1, mark.css("img[width='22'][height='23'][alt='']").size
    assert_equal "×#{count}", mark.at_css("b").text
    assert_equal "#{count} tickets for the cEDH European Championship", mark.at_css(".sr-only").text
  end

  def assert_plain(event)
    tickets(event).each do |card|
      assert_empty card.css("[data-road-mark], .rd-x")
      assert_equal 2, card.at_css("[data-ticket-date]").element_children.size
    end
  end

  def sign_in(user)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end

  test "a listed qualifier's ticket has the mark on /events, the landing and /my-events; others are as today" do
    @excluded = tournament("Excluded Cup", days: 7, tickets: 3)
    @excluded.update_columns(road_excluded: true) # rubocop:disable Rails/SkipsModelValidations

    get events_path
    assert_marked(@qualifier, 2)
    assert_plain(@plain)
    assert_plain(@excluded)

    get root_path
    assert_marked(@qualifier, 2)

    user = User.create!(name: "Road Player", email_address: "road-player@example.com", password: "password123")
    Registrations::Enroll.call(event: @qualifier, player: user.player)
    sign_in(user)
    get my_events_path(view: "grid")
    assert_marked(@qualifier, 2)
  end

  test "with the module off no ticket has the mark" do
    Features.settings = Features.settings.merge(road: false)
    get events_path
    assert_plain(@qualifier)
    assert_select ".rd-x", count: 0
  end

  test "before the end the event page says how many tickets it gives" do
    get play_event_path(@qualifier.slug)
    assert_select ".md\\:order-last > section.rd-evcard[data-road-event]:first-child", count: 1 do
      assert_select "img[width='74']"
      assert_select ".rd-eyebrow", text: "Qualifier · cEDH European Championship"
      assert_select "b.rd-big", text: "This tournament gives 2 tickets to the Euro"
      assert_select "p", text: "When the tournament ends, the organizer says who gets each ticket."
      assert_select "a.rd-go[href=?]", road_path, text: "See the Road to Euro →"
      assert_select ".rd-tk", count: 0
    end
  end

  test "after the end the event page names the winner, one chip per holder and what is still to give" do
    finish(@qualifier)
    second = @qualifier.event_participants.find_by(final_position: 2)
    @qualifier.road_tickets.create!(event_participant: second, number: 1)
    winner = @qualifier.event_participants.find_by(final_position: 1)

    get play_event_path(@qualifier.slug)
    assert_select "section.rd-evcard[data-road-event]" do
      assert_select "b.rd-big", text: "Gave 2 tickets to the Euro"
      assert_select "p", text: "Won by #{winner.player.name} · the tickets went to:"
      assert_select ".rd-tks .rd-tk", count: 1
      assert_select ".rd-tk b", text: second.player.name
      assert_select ".rd-tk", text: /2nd/
      assert_select ".rd-wait", text: "1 still to give"
    end

    third = @qualifier.event_participants.find_by(final_position: 3)
    @qualifier.road_tickets.create!(event_participant: third, number: 2)
    get play_event_path(@qualifier.slug)
    assert_select ".rd-tks .rd-tk", count: 2
    assert_select "[data-road-event] .rd-wait", count: 0
  end

  test "a top cut still being played after its last day still says what it gives" do
    @qualifier.update_columns(state: "single_elimination", start_time: 1.day.ago.change(hour: 10), # rubocop:disable Rails/SkipsModelValidations
                              end_time: 1.day.ago.change(hour: 22))
    get play_event_path(@qualifier.slug)
    assert_select "[data-road-event] b.rd-big", text: "This tournament gives 2 tickets to the Euro"
  end

  test "after the end with no holder yet the page says what is still to give, without an empty list" do
    finish(@qualifier)
    get play_event_path(@qualifier.slug)
    assert_select "[data-road-event] .rd-tks", count: 0
    assert_select "[data-road-event] p", text: /\AWon by .+\z/
    assert_select "[data-road-event] .rd-wait", text: "2 still to give"
  end

  test "no card for a plain tournament, an excluded qualifier or with the module off" do
    get play_event_path(@plain.slug)
    assert_select "[data-road-event]", count: 0

    @qualifier.update_columns(road_excluded: true) # rubocop:disable Rails/SkipsModelValidations
    get play_event_path(@qualifier.slug)
    assert_select "[data-road-event]", count: 0

    @qualifier.update_columns(road_excluded: false) # rubocop:disable Rails/SkipsModelValidations
    Features.settings = Features.settings.merge(road: false)
    get play_event_path(@qualifier.slug)
    assert_select "[data-road-event]", count: 0
  end

  test "the organizer's page shows their tickets first in the figures, given and still to give" do
    played = finish(tournament("Played Qualifier", days: -3, tickets: 3))
    played.road_tickets.create!(event_participant: played.event_participants.find_by(final_position: 1), number: 1)

    get organizer_profile_path(@organizer.user.handle)
    assert_select "dl[data-organizer-stats] > div.rd-ostat[data-stat=euro]:first-child", count: 1 do
      assert_select "dd img[width='30']"
      assert_select "dd", text: "×5"
      assert_select "dt", text: "1 given · 2 still to give"
      assert_select "dt i", text: "2 still to give"
    end

    played.road_tickets.create!(event_participant: played.event_participants.find_by(final_position: 2), number: 2)
    played.road_tickets.create!(event_participant: played.event_participants.find_by(final_position: 3), number: 3)
    get organizer_profile_path(@organizer.user.handle)
    assert_select "[data-stat=euro] dt", text: "3 given"
    assert_select "[data-stat=euro] dt i", count: 0
  end

  test "no organizer stat without a listed qualifier or with the module off" do
    get organizer_profile_path(@organizer.user.handle)
    assert_select "[data-stat=euro]", count: 1

    Features.settings = Features.settings.merge(road: false)
    get organizer_profile_path(@organizer.user.handle)
    assert_select "[data-stat=euro]", count: 0

    Features.settings = nil
    Event.where(event_organizer: @organizer).update_all(road_ticket_count: nil) # rubocop:disable Rails/SkipsModelValidations
    get organizer_profile_path(@organizer.user.handle)
    assert_select "[data-stat=euro]", count: 0
    assert_select "dl[data-organizer-stats] > div", count: 3
  end
end
