# frozen_string_literal: true

require "test_helper"

# The short notices (shared/_notices): one look and one place, in the top bar, on every layout (owner, 2026-12-24).
class FlashToastTest < ActionDispatch::IntegrationTest
  test "a notice leaves by itself after four seconds and an alert stays until its button" do
    page = notices(notice: "Saved", alert: "Not saved")
    notice = page.at_css("[data-flash=notice]")
    alert = page.at_css("[data-flash=alert]")

    assert_equal %w[status 4000], [notice["role"], notice["data-flash-after-value"]]
    assert_equal "Saved", notice.text.strip
    assert_nil notice.at_css("button")

    assert_equal "alert", alert["role"]
    assert_nil alert["data-flash-after-value"]
    assert_includes alert["class"].split, "notice-alert"
    assert_equal I18n.t("common.close"), alert.at_css("button[data-action='flash#close']")["aria-label"]
  end

  test "a player's confirmation is a notice like the others, and a flash without words draws nothing" do
    page = notices("bell_notice" => "Decklist saved", "notice" => nil, "alert" => "")

    assert_equal ["bell_notice"], page.css("[data-flash]").pluck("data-flash")
    assert_equal "4000", page.at_css("[data-flash]")["data-flash-after-value"]
  end

  test "the text is written as text" do
    assert_equal "<b>Ana</b>", notices(alert: "<b>Ana</b>").at_css(".notice-text").text
  end

  test "every layout shows them in the top bar, in the page's language" do
    tournament = TournamentBuilder.build(players: 2, organizer: event_organizers(:standard_organizer))
    # A sign-in refused: said inside its card (layouts/auth), not in the corner too.
    post session_path, params: { session: { email_address: "nobody@example.com", password: "wrong" } }
    follow_redirect!
    assert_select "[data-auth-card] [data-flash=alert]", 1
    assert_select "#notices [data-flash]", 0

    sign_in users(:player_one)
    assert_select "header.topbar #notices [data-flash=notice]", 1 # layouts/public (Home)

    get play_me_path(tournament.slug)
    follow_redirect!
    # layouts/play
    assert_select "header.topbar #notices [data-flash=bell_notice]", text: I18n.t("play.not_a_participant")
    assert_select "[data-flash]", 1

    get organizer_tournament_path(tournament, locale: :pt)
    follow_redirect! while response.redirect?
    assert_select "header.topbar #notices [data-flash=alert]", 1 # layouts/application
    assert_select "[data-flash]", 1
  end

  private

  def notices(messages)
    Nokogiri::HTML5.fragment(ApplicationController.render(partial: "shared/notices", locals: { messages: messages }))
  end

  def sign_in(user)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    follow_redirect!
  end
end
