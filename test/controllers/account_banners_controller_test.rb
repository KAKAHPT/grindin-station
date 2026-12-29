# frozen_string_literal: true

require "test_helper"

# Adjust banner (2026-12-27): the account's window saves the banner and its place alone, in the page.
class AccountBannersControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
  PLACE = { ratio: 1.7778, wide: { x: 0.5, y: 0.61, zoom: 1 }, phone: { x: 0.47, y: 0.6, zoom: 1.25 } }.freeze

  setup do
    @user = users(:player_one)
    post session_path, params: { session: { email_address: @user.email_address, password: "password123" } }
  end

  test "a chosen banner and its place are saved together, and the page changes in place" do
    save_banner(banner: picture, place: PLACE.to_json)

    assert_response :success
    assert_equal 0.61, @user.reload.banner_position.dig("wide", "y")
    assert_equal 1.25, @user.banner_position.dig("phone", "zoom")
    assert_select "turbo-stream[action=replace][target=account_banner]"
    assert_select "turbo-stream[action=replace][target=banner_adjust]"
    assert_match I18n.t("accounts.banner.saved"), response.body
  end

  test "the place of a banner already there changes alone" do
    save_banner(banner: picture)
    blob = @user.reload.banner.blob

    assert_no_difference("ActiveStorage::Blob.count") { save_banner(place: PLACE.to_json) }
    assert_equal blob, @user.reload.banner.blob
    assert @user.banner_place.set?("phone")
  end

  test "a file that is not a picture is refused in the window, the banner there stays" do
    save_banner(banner: picture, place: PLACE.to_json)
    blob = @user.reload.banner.blob

    text = Rack::Test::UploadedFile.new(StringIO.new("not a picture"), "image/jpeg", original_filename: "x.jpg")
    save_banner(banner: text, place: PLACE.to_json)
    assert_response :unprocessable_content
    assert_select "turbo-stream[target=banner_adjust_error]"
    assert_select "turbo-stream[target=account_banner]", 0
    assert_equal blob, User.find(@user.id).banner.blob
  end

  test "nothing to save, a typed text for a file and odd places are refused or left out" do
    save_banner(place: PLACE.to_json)
    assert_response :unprocessable_content
    save_banner(banner: "typed")
    assert_response :unprocessable_content
    assert_not @user.reload.banner.attached?

    save_banner(banner: picture, place: "{")
    assert_response :success
    assert_nil @user.reload.banner_place
  end

  test "the rest of the account cannot be changed here" do
    patch account_banner_path, params: { banner: picture, name: "Other", user: { name: "Other", admin: true } },
                               as: :turbo_stream
    assert_not_equal "Other", @user.reload.name
    assert_not @user.admin?
  end

  test "without a turbo stream it goes back to the account" do
    patch account_banner_path(locale: :pt), params: { banner: picture }
    assert_redirected_to account_path(locale: :pt)
  end

  test "a visitor is sent to sign in" do
    delete session_path(Session.last)
    save_banner(banner: picture)
    assert_redirected_to new_session_path
  end

  test "the account has the button once there is a banner, and the window" do
    get account_path
    assert_select "[data-banner-field] [data-adjust-banner]", 0
    assert_select "[data-banner-field] button[type=button][data-add-banner]", 1
    assert_select "dialog#banner_adjust form[action='#{account_banner_path}']"

    save_banner(banner: picture)
    get account_path(locale: :pt)
    assert_select "[data-banner-field] button[type=button][data-adjust-banner]", text: "Editar banner"
  end

  test "a refused save of the account with a new avatar still shows the page and its reason" do
    save_banner(banner: picture, place: PLACE.to_json)
    patch account_path, params: { user: { avatar: picture, name: "Typed", handle: users(:player_two).handle } }

    assert_response :unprocessable_content
    assert_select "[role=alert] li"
    assert_select "#banner_adjust h1", text: @user.reload.name
    assert_select "#banner_adjust[data-picture][data-place*='0.61']"
  end

  test "a refused banner in the account's own save leaves the window with the one that is there" do
    save_banner(banner: picture)
    text = Rack::Test::UploadedFile.new(StringIO.new("not a picture"), "image/jpeg", original_filename: "x.jpg")
    patch account_path, params: { user: { banner: text } }

    assert_response :unprocessable_content
    assert_select "[data-banner-field] [data-account-banner][style*=url]"
    assert_select "[data-adjust-banner]"
  end

  test "the window draws the Player | Judge switch only for a judge whose judge view is public" do
    @user.update!(judge_since: 1.year.ago, judge_kind: "community")
    get account_path
    assert_select "#banner_adjust .pp-switch", 0

    @user.update!(judge_public: true)
    get account_path
    assert_select "#banner_adjust .pp.pp-switched .pp-switch"
    assert_select "#banner_adjust [data-judge-badge]", 0
    assert_select "#banner_adjust [data-judge-type]", 0

    @user.update!(judge_first: true)
    get account_path
    assert_select "#banner_adjust .pp-switch a[aria-current]", text: "Judge"
    assert_select "#banner_adjust [data-judge-type]", 1
  end

  test "the profile wears the place on the screens that were set, and only there" do
    @user.update!(visibility: "public")
    save_banner(banner: picture)
    get profile_path(@user.handle)
    assert_select ".pp-cover:not([style]) picture source[media]"

    save_banner(place: PLACE.slice(:ratio, :wide).to_json)
    get profile_path(@user.handle)
    assert_select ".pp-cover.pp-crop-wide:not(.pp-crop-phone)[style*='--wide-y:0.61'] picture source[media]"

    save_banner(place: PLACE.to_json)
    get profile_path(@user.handle)
    assert_select ".pp-cover.pp-crop-wide.pp-crop-phone[style*='--phone-zoom:1.25'] img[data-profile-banner]"
    assert_select ".pp-cover source", 0
  end

  private

  def picture = fixture_file_upload("cover2.jpg", "image/jpeg")

  def save_banner(**params)
    patch account_banner_path, params: params, as: :turbo_stream
  end
end
