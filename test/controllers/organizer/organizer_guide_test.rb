# frozen_string_literal: true

require "test_helper"

module Organizer
  # Owner, 2026-12-27: the organizer guide (PDF) is downloaded from Organizer mode: a button beside Create on the
  # dashboard and a line in the menu, in the reader's language.
  class OrganizerGuideTest < ActionDispatch::IntegrationTest
    def sign_in(user)
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end

    test "the dashboard has a button that downloads the guide, in the reader's language" do
      sign_in users(:organizer_user)

      { en: ["en", "Organizer guide"], pt: ["pt", "Guia do organizador"],
        es: ["en", "Guía del organizador (en inglés)"] }.each do |locale, (file, words)|
        get organizer_root_path(locale: locale)

        assert_select "[data-dashboard-head] a[data-organizer-guide]", text: words, count: 1 do |(link)|
          assert_equal "/guides/organizer-guide-#{file}-1.pdf", link["href"]
          assert_match(/\AGrindin-Station-.+\.pdf\z/, link["download"])
          assert_equal "false", link["data-turbo"], "Turbo would open the file as a page"
        end
        assert_select "[data-organizer-sidebar] a[data-sidebar-line=guide][download]", text: words, count: 1
      end
    end

    test "the line is in the menu of every page of Organizer mode" do
      sign_in users(:organizer_user)

      [organizer_tournaments_path, organizer_leagues_path, organizer_circuits_path, organizer_settings_path,
       edit_organizer_about_path].each do |path|
        get path
        assert_select "[data-organizer-sidebar] a[data-sidebar-line=guide]", 1, path
      end
    end

    test "both files are there and are PDFs" do
      %w[en pt].each do |locale|
        file = Rails.public_path.join("guides/organizer-guide-#{locale}-1.pdf")
        assert_path_exists file
        assert_equal "%PDF", file.binread(4)
      end
    end
  end
end
