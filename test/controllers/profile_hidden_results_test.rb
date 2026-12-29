# frozen_string_literal: true

require "test_helper"

# The account's "Results on my profile" switch: a public profile can keep its results and events to itself.
# Shown by default; the owner always sees their own.
class ProfileHiddenResultsTest < ActionDispatch::IntegrationTest
  setup do
    @owner = User.create!(name: "Rita Grind", handle: "rita", email_address: "rita@example.com",
                          password: "password123")
    event = TournamentBuilder.build(players: 3, organizer: event_organizers(:standard_organizer), state: :swiss)
    event.event_participants.create!(player: @owner.player, accepted_terms: true, final_position: 3)
    event.update_columns(swiss_rounds_count: 1, top_cut_size: 0, state: "finished") # rubocop:disable Rails/SkipsModelValidations
  end

  test "results show by default" do
    assert_predicate @owner, :show_results?
    get profile_path("rita")

    assert_select "[data-profile-figures]"
    assert_select "[data-profile-events]"
    assert_select "[data-profile-results-hidden]", count: 0
  end

  test "switched off: visitors see the profile without the results band and the events, and a note" do
    @owner.update!(show_results: false)
    get profile_path("rita")

    assert_response :success
    assert_select "h1", text: "Rita Grind"
    assert_select "[data-profile-figures], [data-profile-line], [data-months], [data-commanders], [data-feats]",
                  count: 0
    assert_select "[data-profile-events]", count: 0
    assert_select "[data-profile-empty]", count: 0
    assert_select "[data-profile-results-hidden]", text: I18n.t("profiles.results_hidden")
  end

  test "switched off: the owner still sees their own results, told that only they do" do
    @owner.update!(show_results: false)
    sign_in
    get profile_path("rita")

    assert_select "[data-profile-figures]"
    assert_select "[data-profile-events]"
    assert_select "[data-profile-results-own]", text: I18n.t("profiles.results_only_you")
  end

  test "the account page switches it off and on" do
    sign_in
    get account_path(section: "visibility")
    assert_select "input.switch[type=checkbox][name='user[show_results]'][checked]"

    patch account_path, params: { user: { show_results: "false" } }
    assert_not @owner.reload.show_results?
    patch account_path, params: { user: { show_results: "true" } }
    assert_predicate @owner.reload, :show_results?
  end

  private

  def sign_in
    post session_path, params: { session: { email_address: @owner.email_address, password: "password123" } }
  end
end
