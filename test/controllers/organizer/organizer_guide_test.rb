# frozen_string_literal: true

require "test_helper"

module Organizer
  # The organizer guide (PDF) is downloaded from Organizer mode: a button beside Create on the dashboard and
  # one on My Subscription, in the reader's language. Staff who organize nothing have it in the menu (SidebarTest).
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
          assert_equal "/guides/organizer-guide-#{file}-4.pdf", link["href"]
          assert_match(/\AGrindin-Station-.+\.pdf\z/, link["download"])
          assert_equal "false", link["data-turbo"], "Turbo would open the file as a page"
        end
      end
    end

    test "My Subscription has the guide too, and the organizer's menu does not" do
      sign_in users(:organizer_user)

      { en: ["en", "Organizer guide", "Download"], pt: ["pt", "Guia do organizador", "Descarregar"],
        es: ["en", "Guía del organizador (en inglés)", "Descargar"] }.each do |locale, (file, title, button)|
        get organizer_subscription_path(locale: locale)

        assert_select "[data-subscription-guide] b", text: title, count: 1
        assert_select "[data-subscription-guide] a[download][data-turbo=false]", text: button, count: 1 do |(link)|
          assert_equal "/guides/organizer-guide-#{file}-4.pdf", link["href"]
          assert_equal "#{button}: #{title}", link["aria-label"]
        end
        assert_select "[data-organizer-sidebar] [data-sidebar-line=guide]", 0
        assert_no_match(/translation[ _]missing/i, response.body)
      end
    end

    test "the address of an earlier guide leads to the one there is" do
      %w[en pt].product([1, 2, 3]).each do |locale, number|
        get "/guides/organizer-guide-#{locale}-#{number}.pdf"
        assert_redirected_to "/guides/organizer-guide-#{locale}-4.pdf"
      end
    end

    test "both files are there and are PDFs" do
      %w[en pt].each do |locale|
        file = Rails.public_path.join("guides/organizer-guide-#{locale}-4.pdf")
        assert_path_exists file
        assert_equal "%PDF", file.binread(4)
      end
    end
  end
end
