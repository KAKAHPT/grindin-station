# frozen_string_literal: true

require "test_helper"

# The organizer sets a name, logo and banner of their own (Organizer profile editor); the organizer page, the
# organizers list and "organized by" show them, while the player profile keeps the person's.
class OrganizerBrandTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:organizer_user)
    post session_path, params: { session: { email_address: @user.email_address, password: "password123" } }
  end

  def save_brand
    patch organizer_about_path, params: {
      event_organizer: { name: "Coimbra Cup", logo: fixture_file_upload("cover1.jpg", "image/jpeg"),
                         banner: fixture_file_upload("cover2.jpg", "image/jpeg") }
    }
  end

  test "the editor saves the organizer's name, logo and banner, not the person's" do
    get edit_organizer_about_path
    assert_select "input[name='event_organizer[name]'][placeholder=?]", @user.name
    assert_select "input[type=file][name='event_organizer[logo]']"
    assert_select "input[type=file][name='event_organizer[banner]']"

    save_brand

    assert_redirected_to edit_organizer_about_path
    organizer = @user.reload.event_organizer
    assert_equal "Coimbra Cup", organizer[:name]
    assert organizer.logo.attached?
    assert organizer.banner.attached?
    assert_not @user.avatar.attached?
    assert_not @user.banner.attached?
  end

  test "the organizer page and the organizers list show the organizer's name and logo" do
    save_brand

    get organizer_profile_path(@user.handle)
    assert_select "h1", text: "Coimbra Cup"
    assert_select "[data-organizer-header][data-organizer-banner]"
    assert_select "[data-organizer-header] img[data-organizer-logo]"

    get organizers_path
    assert_select "[data-organizer='#{@user.handle}'] h2 a", text: "Coimbra Cup"
    get organizers_path(q: "coimbra")
    assert_select "[data-organizer='#{@user.handle}']"
  end

  test "circuits say they are organized by the organizer's name" do
    save_brand
    circuit = Circuit.create!(name: "Liga Centro", event_organizer: @user.event_organizer)

    get circuit_path(circuit)

    assert_includes response.body, "Coimbra Cup"
  end

  test "the player profile keeps the person's name" do
    save_brand

    get profile_path(@user.handle)

    assert_select "h1", text: @user.name
  end

  test "a file that is not an image is refused and nothing is saved" do
    patch organizer_about_path, params: {
      event_organizer: { name: "Coimbra Cup", logo: fixture_file_upload("not-an-image.txt", "text/plain") }
    }

    assert_response :unprocessable_content
    assert_nil @user.reload.event_organizer[:name]
  end
end
