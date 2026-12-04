# frozen_string_literal: true

require "application_system_test_case"

# A picture over its field's limit is refused on the spot: a dialog says its size and the limit, the field is emptied
# and nothing is sent (above 10 MB the proxy used to answer with a bare, unstyled page). A picture within the limit
# goes on as before.
class FileTooBigTest < ApplicationSystemTestCase
  setup do
    @organizer = users(:organizer_user)
    sign_in_as(@organizer)
    visit account_path
  end

  test "a banner over 4 MB is refused in a dialog and the field is emptied" do
    attach_file "user[banner]", big_file(5), make_visible: true

    within("[data-banner-field] dialog[data-file-too-big][open]") do
      assert_selector "h3", text: "Picture too big"
      assert_text "This picture is 5.0 MB. The limit is 4 MB"
      # Centred on the screen, not stuck to its top corner.
      box = page.evaluate_script(<<~JS)
        (() => {
          const r = document.querySelector("dialog[open]").getBoundingClientRect();
          return [r.left, document.documentElement.clientWidth - r.right];
        })()
      JS
      assert_in_delta box[0], box[1], 2
      click_button "OK"
    end
    assert_no_selector "dialog[data-file-too-big][open]"
    assert_equal 0, page.evaluate_script("document.querySelector('[name=\"user[banner]\"]').files.length")
    assert_selector "[data-banner-field] [data-file-field-target=name]", text: "No file chosen"
    assert_no_selector "[data-banner-field] img[src^='blob:']"
  end

  test "an avatar over 2 MB is refused; one within the limit is kept" do
    attach_file "user[avatar]", big_file(3), make_visible: true
    assert_selector "dialog[data-file-too-big][open]", text: "The limit is 2 MB"
    click_button "OK"

    attach_file "user[avatar]", file_fixture("cover1.jpg"), make_visible: true
    assert_no_selector "dialog[data-file-too-big][open]"
    assert_selector "img[data-image-preview-target='image'][src^='blob:']"
  end

  private

  def big_file(megabytes)
    path = Rails.root.join("tmp/big-#{megabytes}mb.jpg")
    File.binwrite(path, "\xFF\xD8\xFF".b + ("\0" * ((megabytes * 1_048_576) - 3)))
    path
  end
end
