# frozen_string_literal: true

require "application_system_test_case"

# A chosen banner, cover or logo shows on the form at once, before Save (2026-12-13): nobody has to leave the
# page to see it took. Nothing is stored until the form is saved.
class PicturePreviewTest < ApplicationSystemTestCase
  setup do
    @user = users(:organizer_user)
    @organizer = event_organizers(:standard_organizer)
    sign_in_as(@user)
  end

  test "About shows the new logo and banner before Save" do
    visit edit_organizer_about_path

    choose_picture("event_organizer[banner]", "[data-picture-preview='banner']")
    choose_picture("event_organizer[logo]", "[data-picture-preview='logo']")
    assert_not @organizer.reload.banner.attached?
    assert_not @organizer.logo.attached?
  end

  test "a logo over the limit is refused and the picture that was there comes back" do
    visit edit_organizer_about_path
    choose_picture("event_organizer[logo]", "[data-picture-preview='logo']")

    big = Tempfile.new(["big", ".jpg"]).tap { |file| file.write("x" * (User::AVATAR_MAX_SIZE + 1)) && file.flush }
    attach_file "event_organizer[logo]", big.path, make_visible: true
    assert_selector "dialog[open][data-file-too-big]"
    assert_selector "[data-picture-preview='logo'] img[data-image-preview-target='image'][hidden]", visible: :all
  end

  test "a tournament's cover shows before Save" do
    tournament = TournamentBuilder.build(players: 4, organizer: @organizer, state: :registration_open)
    visit edit_organizer_tournament_path(tournament)

    choose_picture("tournament[cover]", "[data-picture-preview='cover']")
    assert_not tournament.reload.cover.attached?
  end

  test "a new league's cover shows before Save" do
    visit new_organizer_league_path

    choose_picture("league[cover]", "[data-picture-preview='cover']")
  end

  test "a circuit's banner shows before Save" do
    visit new_organizer_circuit_path

    choose_picture("circuit[banner]", "[data-picture-preview='banner']")
  end

  test "a picture already saved shows in the same place" do
    @organizer.banner.attach(io: File.open(file_fixture("cover2.jpg")), filename: "b.jpg", content_type: "image/jpeg")
    visit edit_organizer_about_path

    assert_selector "[data-picture-preview='banner'] img[data-image-preview-target='image']:not([hidden])"
    assert_selector "[data-picture-preview='logo'] img[data-image-preview-target='image'][hidden]", visible: :all
  end

  private

  def choose_picture(field, box)
    assert_selector "#{box} img[data-image-preview-target='image'][hidden]", visible: :all
    attach_file field, file_fixture("cover1.jpg"), make_visible: true
    assert_selector "#{box} img[data-image-preview-target='image'][src^='blob:']"
  end
end
