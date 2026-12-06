# frozen_string_literal: true

require "test_helper"
require "rake"

# A personal account that runs events through a separate organizer account (the owner's player account and the
# cEDH PT organizer account): the player's profile says so and links to that organizer. Set with a task, never
# by the account itself.
class ProfileOrganizesAsTest < ActionDispatch::IntegrationTest
  setup do
    @player = users(:player_one)
    @organizer = users(:organizer_user).event_organizer
    @player.update!(organizes_as: @organizer)
  end
  teardown { Features.settings = nil }

  test "the profile links to the organizer's page, with the organizer's name" do
    get profile_path(@player.handle)

    assert_response :success
    assert_select "a[data-profile-organizes-as][href=?]", organizer_profile_path("organizer-user"),
                  text: I18n.t("profiles.organizes_as", name: @organizer.name)
  end

  test "while the organizers module is paused the link opens the organizer account's profile" do
    Features.settings = Features::NAMES.index_with(true).merge(organizers: false)

    get profile_path(@player.handle)

    assert_select "a[data-profile-organizes-as][href=?]", profile_path("organizer-user")
  end

  test "no link to a suspended organizer, and none without the setting" do
    @organizer.update!(suspended_at: Time.current)
    get profile_path(@player.handle)
    assert_select "a[data-profile-organizes-as]", count: 0

    get profile_path(users(:player_two).handle)
    assert_select "a[data-profile-organizes-as]", count: 0
  end

  test "the account form cannot set it" do
    post session_path, params: { session: { email_address: users(:player_two).email_address, password: "password123" } }
    patch account_path, params: { user: { organizes_as_id: @organizer.id } }

    assert_nil users(:player_two).reload.organizes_as_id
  end

  test "the task links a player account to an organizer account by their e-mails, and records it" do
    Rails.application.load_tasks unless Rake::Task.task_defined?("grindin:organizes_as")
    Rake::Task["grindin:organizes_as"].reenable
    other = users(:player_two)

    assert_difference -> { AuditEvent.where(action: "organizes_as_set").count }, 1 do
      capture_io { Rake::Task["grindin:organizes_as"].invoke(other.email_address, users(:organizer_user).email_address) }
    end
    assert_equal @organizer, other.reload.organizes_as
  end
end
