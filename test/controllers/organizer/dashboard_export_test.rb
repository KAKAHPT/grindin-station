# frozen_string_literal: true

require "test_helper"

module Organizer
  # The dashboard's Export (owner's option A, 2026-12-16): every event the viewer runs or works as a CSV, nobody's
  # e-mail, audited.
  class DashboardExportTest < ActionDispatch::IntegrationTest
    def sign_in(user)
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end

    def lines = response.body.delete_prefix("﻿").split("\r\n")

    test "one line per event, the viewer's only, with no e-mail, audited" do
      mine = TournamentBuilder.build(players: 3, organizer: event_organizers(:standard_organizer),
                                     state: :registration_open)
      mine.update!(name: "Lisbon Open", address: "Rua Augusta 1, Lisboa", maximum_participants: 32)
      someone = EventOrganizer.create!(user: users(:player_one))
      theirs = TournamentBuilder.build(players: 2, organizer: someone, state: :registration_open)
      sign_in users(:organizer_user)

      assert_difference -> { AuditEvent.where(action: "data_exported").count }, 1 do
        get organizer_dashboard_export_path
      end

      assert_response :success
      assert_equal "text/csv", response.media_type
      assert_match(/attachment; filename="grindin-events-\d{4}-\d{2}-\d{2}\.csv"/,
                   response.headers["Content-Disposition"])
      assert_equal "Name,Type,Start,End,Place,Players,Limit,Waiting,State,Time zone", lines.first
      row = lines.find { |line| line.start_with?("Lisbon Open,") }
      stamp = '\d{4}-\d{2}-\d{2} \d{2}:\d{2}'
      place = '"Rua Augusta 1, Lisboa"'
      assert_match(%r{\ALisbon Open,Tournament,#{stamp},#{stamp},#{place},3,32,0,registration_open,Europe/Lisbon\z},
                   row)
      assert_not_includes response.body, theirs.name
      assert_not_includes response.body, "@"
      assert_equal "dashboard_events", AuditEvent.where(action: "data_exported").last.data["kind"]
    end

    test "a date to be announced leaves Start and End blank" do
      event = TournamentBuilder.build(players: 0, organizer: event_organizers(:standard_organizer), state: :draft)
      event.update_columns(name: "Soon Cup", date_tba: true) # rubocop:disable Rails/SkipsModelValidations
      sign_in users(:organizer_user)

      get organizer_dashboard_export_path

      assert_includes lines, "Soon Cup,Tournament,,,,0,,0,draft,Europe/Lisbon"
    end

    test "staff export the events they work" do
      judge = User.create!(name: "Floor Judge", email_address: "floor-judge@example.com", password: "password123")
      EventStaff.create!(event: events(:small_tournament), user: judge, role: "judge")
      sign_in judge

      get organizer_dashboard_export_path

      assert_response :success
      assert_equal 2, lines.size
      assert lines.last.start_with?(events(:small_tournament).name)
    end

    test "a visitor is sent to sign in" do
      get organizer_dashboard_export_path

      assert_redirected_to new_session_path
    end
  end
end
