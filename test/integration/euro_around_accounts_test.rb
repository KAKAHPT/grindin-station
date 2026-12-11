# frozen_string_literal: true

require "test_helper"

# What happens to the championship's roles when the account or the organizer behind them goes away.
class EuroAroundAccountsTest < ActionDispatch::IntegrationTest
  include EuroStaff

  setup do
    @country = euro_country_to(users(:player_two), country: "ES")
    @regional = euro_regional_to(users(:player_three), parent: @country)
  end

  test "deleting an account ends its roles and the regional TOs under it, who are told" do
    Accounts::Anonymize.call(user: users(:player_two))

    assert_not_predicate @country.reload, :active?
    assert_not_predicate @regional.reload, :active?
    assert_empty Euro::Role.for(users(:player_three))
    notice = Notification.where(user: users(:player_three), kind: "euro_role_removed").last
    assert_equal @regional, notice.subject
    assert_includes AuditEvent.where(action: "euro_role_removed").map(&:subject), @regional
  end

  test "deleting a regional TO's account leaves the country TO in place" do
    Accounts::Anonymize.call(user: users(:player_three))

    assert_not_predicate @regional.reload, :active?
    assert_predicate @country.reload, :active?
  end

  test "an organizer with a role cannot be revoked; once the role is removed the revoke goes through" do
    euro_sign_in users(:admin_user)
    organizer = users(:player_three).event_organizer

    assert_no_difference -> { EventOrganizer.count } do
      patch admin_revoke_organizer_path(organizer)
    end
    assert_equal I18n.t("admin.organizers.revoke_refused_euro"), flash[:alert]

    Euro::Roles::Remove.call(by: users(:admin_user), role: @regional)
    patch admin_revoke_organizer_path(organizer)

    assert_nil EventOrganizer.find_by(id: organizer.id)
    assert_nil @regional.reload.event_organizer_id
  end

  test "a suspended organizer's role opens nothing until the organizer is restored" do
    organizer = users(:player_two).event_organizer
    organizer.update!(suspended_at: Time.current)

    assert_empty Euro::Role.for(users(:player_two))
    assert_not_predicate Euro::Access.new(users(:player_two)), :staff?
    euro_sign_in users(:player_two)
    get eurostaff_root_path
    assert_response :not_found

    organizer.update!(suspended_at: nil)
    get eurostaff_root_path
    assert_response :success
  end

  test "the championship is created once" do
    Euro::Championship.delete_all

    assert_equal Euro::Championship.current, Euro::Championship.current
    assert_equal 1, Euro::Championship.count
  end
end
