# frozen_string_literal: true

require "application_system_test_case"

# What a small private event's phones ran into in the night of tests of 2026-12-25.
class SmallEventsPhoneTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength
  include ActiveJob::TestHelper

  test "the Judge Center's buttons stay on a phone's screen with a long judge's name" do
    users(:organizer_user).update!(name: "Associação cEDH de Coimbra e Figueira da Foz")
    event = playing
    use_phone_viewport(width: 375, height: 667)
    sign_in_as(users(:organizer_user))
    visit organizer_tournament_judge_calls_path(event)
    assert_selector "[data-judge-center] [data-judges]"

    out = page.evaluate_script(<<~JS)
      [...document.querySelectorAll("[data-judge-center] :is(a, button, select, summary, input:not([type=hidden]))")]
        .filter((el) => el.checkVisibility({ checkOpacity: true, checkVisibilityCSS: true }) && !el.closest(".sr-only"))
        .filter((el) => el.getBoundingClientRect().right > 376).map((el) => el.title || el.innerText)
    JS
    assert_empty out
  end

  test "the Judge Center left open goes to the next round by itself" do
    event = playing
    clear_enqueued_jobs
    sign_in_as(users(:organizer_user))
    visit organizer_tournament_judge_calls_path(event)
    live!
    next_round(event)
    settle

    assert_selector "[data-judge-tables] h2", text: /round 2/i, wait: 8
    offered = all("[data-judge-add-call] [name=pod_id] option", visible: :all).map(&:value)
    assert_equal [2], Pod.where(id: offered).map { |pod| pod.round.number }.uniq
  end

  test "a reason typed at the league's desk stays with its table when the one before it ends" do
    league = LeagueBuilder.build(players: 12, organizer: event_organizers(:standard_organizer))
    pods =
      league.event_participants.order(:created_at).each_slice(4).map do |four|
        LeagueBuilder.fill_table!(league, four)
      end
    clear_enqueued_jobs
    sign_in_as(users(:organizer_user))
    visit organizer_league_path(league, tab: "tables")
    live!
    shown = all("[data-pending-table]").pluck("data-pending-table")
    first, middle = pods.map(&:league_table).index_by(&:id).values_at(*shown)
    within("[data-pending-table='#{middle.id}']") do
      find("[data-cancel-table] summary").click
      find("[name=reason]").set("Faltou um jogador")
    end
    Results::Apply.call(pod: first.pod, type: "Win", winner: first.pod.seatings.first.event_participant)
    Turbo::StreamsChannel.broadcast_refresh_later_to(league, :tables)
    settle

    assert_selector "[data-pending-table]", count: 2, wait: 8
    assert_equal "Faltou um jogador", find("[data-pending-table='#{middle.id}'] [name=reason]").value
  end

  test "Back to My table shows the round being played" do
    event = playing
    player = event.event_participants.first
    clear_enqueued_jobs
    use_phone_viewport
    sign_in_as(account(player))
    visit play_me_path(event.slug)
    live!
    page.execute_script("Turbo.visit('#{play_standings_path(event.slug)}')")
    assert_current_path(/standings/)
    next_round(event)
    settle
    page.go_back

    assert_selector "#my_table .mt-round", text: "2", wait: 10
  end

  test "I won without network says it was not sent" do
    event = playing
    use_phone_viewport
    sign_in_as(account(event.rounds.sole.pods.first.seatings.first.event_participant))
    visit play_me_path(event.slug)
    live!
    page.driver.browser.network_conditions = { offline: true, latency: 0, throughput: 0 }
    click_button "I won"

    assert_selector "#notices .notice-alert", text: I18n.t("common.no_network")
    assert_selector "[data-report-buttons] button:not([disabled])", minimum: 2
  ensure
    page.driver.browser.delete_network_conditions
    page.driver.browser.logs.get(:browser)
  end

  private

  def playing
    event = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer),
                                    state: :registration_closed)
    event.update!(self_report_enabled: true, result_confirmation: "none", swiss_rounds_count: 3, top_cut_size: 0)
    event.update!(state: :swiss)
    event.reload.rounds.sole.update!(published: true, started_at: Time.current)
    event.reload
  end

  def next_round(event)
    round = event.rounds.max_by(&:number)
    round.pods.each { |pod| Results::Apply.call(pod: pod, type: "Win", winner: pod.seatings.first.event_participant) }
    Round.find(round.id).close!
    event.reload.rounds.max_by(&:number).update!(published: true, started_at: Time.current)
  end

  def account(participant) = participant.player.user.tap { |user| user.update!(password: "password123") }

  # The jobs of the site, as the worker runs them: a refresh is asked for half a second later.
  def settle
    3.times do
      sleep 0.6
      perform_enqueued_jobs
    end
  end

  def live!
    assert_selector "turbo-cable-stream-source[connected]", visible: :all, wait: 12
    assert_no_selector "turbo-cable-stream-source:not([connected])", visible: :all, wait: 12
  end
end
