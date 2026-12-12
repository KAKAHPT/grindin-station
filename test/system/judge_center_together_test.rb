# frozen_string_literal: true

require "application_system_test_case"

# Two judges in the Judge Center at the same time (owner, 2026-12-12: everyone does their own work, nothing they
# are doing is lost, they only notice the notices). One writes notes and messages the team; the other, in the
# middle of typing a message, then with a seat menu open, keeps all of it and sees the notes and the bell arrive.
class JudgeCenterTogetherTest < ApplicationSystemTestCase
  include ActiveJob::TestHelper

  setup do
    @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    @tournament.rounds.create!(type: SwissRound, number: 1).update!(published: true, started_at: Time.current)
    @pod = @tournament.rounds.first.pods.order(:number).first
    @judge = User.create!(name: "Second Judge", email_address: "judge-#{SecureRandom.hex(3)}@example.com",
                          password: "password123")
    EventStaff.create!(event: @tournament, user: @judge, role: "judge")
    users(:organizer_user).notifications.update_all(read_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    clear_enqueued_jobs
  end

  test "a judge mid-work keeps everything while another judge writes and messages the team" do # rubocop:disable Metrics/BlockLength
    Capybara.using_session(:first) do
      sign_in_as(users(:organizer_user))
      visit organizer_tournament_judge_calls_path(@tournament)
      assert_streams_connected
      find("[data-message-open=players]").click
      within("dialog[data-message-dialog=players]") { find("textarea").fill_in(with: "Round 2 starts at three") }
      page.execute_script("window.liveMarker = true")
      assert_no_selector "[data-unread-count]"
    end

    Capybara.using_session(:second) do
      sign_in_as(@judge)
      visit organizer_tournament_judge_calls_path(@tournament)
      first("[data-seat-menu] summary").click
      click_link "Write a note"
      within("turbo-frame#modal") do
        fill_in "note[body]", with: "Shuffled too little"
        click_button "Save note"
      end
      assert_selector "turbo-frame#modal [data-judge-note]", text: "Shuffled too little"
      find("turbo-frame#modal textarea").send_keys(:escape)
      assert_no_selector "turbo-frame#modal [data-judge-sheet]"
      find("[data-message-open=team]").click
      within("dialog[data-message-dialog=team]") do
        find("textarea").fill_in(with: "Need a second opinion at table 1")
        click_button I18n.t("organizer.staff_messages.send")
      end
      assert_text(/sent/i)
    end
    perform_enqueued_jobs

    Capybara.using_session(:first) do
      assert_selector "[data-judge-latest-notes] [data-judge-note]", text: "Shuffled too little"
      assert_selector "[data-unread-count]", text: "1"
      assert page.evaluate_script("window.liveMarker === true"), "the page was not reloaded"
      assert page.evaluate_script("document.querySelector('dialog[data-message-dialog=players]').open"),
             "the dialog stays open"
      assert_equal "Round 2 starts at three",
                   page.evaluate_script("document.querySelector('dialog[data-message-dialog=players] textarea').value")

      find("dialog[data-message-dialog=players] textarea").send_keys(:escape)
      all("[data-seat-menu] summary")[4].click
      assert_selector "[data-seat-menu][open]", count: 1
    end

    note_from_second_judge("Asked for a deck check")
    perform_enqueued_jobs

    Capybara.using_session(:first) do
      assert_selector "[data-judge-latest-notes] [data-judge-note]", text: "Asked for a deck check"
      assert_selector "[data-seat-menu][open]", count: 1
      assert page.evaluate_script("window.liveMarker === true"), "the page was not reloaded"
    end

    Capybara.using_session(:second) do # the author's own page shows their notes too, behind the sheet
      assert_selector "[data-judge-latest-notes] [data-judge-note]", text: "Asked for a deck check"
      assert_selector "turbo-frame#modal [data-judge-note]", text: "Asked for a deck check"
    end
  end

  private

  def note_from_second_judge(text)
    Capybara.using_session(:second) do
      all("[data-seat-menu] summary")[1].click
      click_link "Write a note"
      within("turbo-frame#modal") do
        fill_in "note[body]", with: text
        click_button "Save note"
      end
      assert_selector "turbo-frame#modal [data-judge-note]", text: text
    end
  end

  def assert_streams_connected
    assert_selector "turbo-cable-stream-source[connected]", visible: :all
    assert_no_selector "turbo-cable-stream-source:not([connected])", visible: :all
  end
end
