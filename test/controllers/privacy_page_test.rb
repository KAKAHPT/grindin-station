# frozen_string_literal: true

require "test_helper"

# /privacy: the privacy notice in the three languages, linked from every page layout's footer and from the two forms
# that collect an e-mail without an account (sign-up, organiser waiting list).
class PrivacyPageTest < ActionDispatch::IntegrationTest
  test "renders without signing in, with the rights, retention and the complaint authority" do
    get privacy_path

    assert_response :success
    assert_select "h1", text: "Privacy"
    assert_select "[data-privacy] h2", text: "Your rights"
    assert_select "[data-privacy] li", text: "Security log: 12 months."
    assert_select "[data-privacy] a[href='https://www.cnpd.pt']"
    assert_select "[data-privacy] a[href=?]", account_path, text: "Account"
  end

  # Judge profile (2026-12-09): what a judge request keeps and what the judge view shows.
  test "says what a judge request keeps and what the judge view shows" do
    get privacy_path

    assert_select "[data-privacy] h3[data-privacy-judges]", text: I18n.t("privacy.judges_title")
    assert_includes response.body, I18n.t("privacy.judges")
  end

  test "says what is read from Moxfield and when a registered list goes public" do
    get privacy_path
    assert_match I18n.t("privacy.data.decks_title"), response.body
    assert_match "unless you set your decklists to private", response.body
    assert_match "Moxfield, from which our server reads the public decks", response.body
  end

  test "says what organizers see of their players and how to stop their messages, only while Community is on" do
    %w[en pt es].each do |locale|
      get privacy_path(locale: locale)
      assert_select "h3[data-privacy-community]", text: I18n.t("community.privacy.title", locale: locale)
      # The account's switch is named as it reads there.
      assert_includes css_select("h3[data-privacy-community] + p").text,
                      I18n.t("accounts.show.organizer_messages", locale: locale)
      assert_select "p[data-privacy-community-emails]", text: I18n.t("community.privacy.emails", locale: locale)
      assert_select "[data-privacy-updated]", text: I18n.t("community.privacy.updated", locale: locale)
    end

    Features.settings = Features.settings.merge(community: false)
    get privacy_path(locale: "en")
    assert_select "[data-privacy-community], [data-privacy-community-emails]", 0
    assert_select "[data-privacy-updated]", text: "Last updated: 1 January 2027"
  ensure
    Features.settings = nil
  end

  test "says what a team's page shows of its players, only while teams are on" do
    %w[en pt es].each do |locale|
      get privacy_path(locale: locale)
      assert_select "p[data-privacy-teams]", text: I18n.t("teams.page.privacy", locale: locale)
    end
    Features.settings = Features.settings.merge(teams: false)
    get privacy_path(locale: "en")
    assert_select "[data-privacy-teams]", 0
  ensure
    Features.settings = nil
  end

  test "is translated" do
    get privacy_path(locale: "pt")
    assert_select "h1", text: "Privacidade"
    assert_select "[data-privacy] h2", text: "Os teus direitos"

    get privacy_path(locale: "es")
    assert_select "h1", text: "Privacidad"
    assert_select "[data-privacy] h2", text: "Tus derechos"
  end

  test "the public, application and play layouts link to it in the footer" do
    get root_path
    assert_select "footer a[data-privacy-link][href=?]", privacy_path

    get events_path
    assert_select "footer a[data-privacy-link][href=?]", privacy_path

    get play_event_path(events(:medium_tournament_registration_open).slug)
    assert_select "footer a[data-privacy-link][href=?]", privacy_path
    # Inside an event the page ends with the same full site footer as the rest of the site.
    assert_select "footer[data-site-footer]", 1
  end

  test "the sign-up form and the waiting list point to it" do
    get new_registration_path
    assert_select "#signup-form [data-privacy-notice] a[href=?]", privacy_path, text: "Privacy"

    get root_path
    assert_select "#waitlist [data-privacy-notice] a[href=?]", privacy_path, text: "Privacy"
  end
end
