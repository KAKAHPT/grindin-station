# frozen_string_literal: true

require "application_system_test_case"

# Owner on staging, 2026-12-16: with a banner the name and the country sit right under the window, beside the picture,
# the @handle right under the picture (on the follower counts' row; under the name and country when a long name makes
# them taller), Follow after that row on a phone, and the Organizer page link in the window's top-right corner, so the
# whole head is shorter. Without a banner the head is as before.
class ProfileHeadUpTest < ApplicationSystemTestCase
  PLACES = <<~JS
    (() => {
      const box = (s) => document.querySelector(s).getBoundingClientRect();
      const banner = box(".pf-banner"), pic = box(".pf-avatar"), name = box(".pf-name");
      const country = box("[data-profile-country]"), handle = box("[data-profile-handle]");
      const link = box("[data-profile-organizer]"), counts = box("[data-follow-counts]");
      const mid = (r) => r.top + r.height / 2;
      return {
        nameGap: Math.round(name.top - banner.bottom),
        countryUnderName: Math.round(country.left - name.left) === 0 && country.top >= name.bottom - 1,
        handleUnderPicture: [Math.round(handle.left - pic.left), Math.round(handle.top - Math.max(pic.bottom, country.bottom))],
        countsOnHandleRow: Math.round(mid(counts) - mid(handle)),
        linkInCorner: [Math.round(banner.right - link.right), Math.round(link.top - banner.top)],
        sideways: document.documentElement.scrollWidth > window.innerWidth
      };
    })()
  JS

  setup do
    @user = users(:organizer_user)
    @user.update!(country: "PT")
    @user.banner.attach(io: file_fixture("cover2.jpg").open, filename: "cover2.jpg", content_type: "image/jpeg")
  end

  [nil, [390, 844], [360, 780]].each do |size|
    test "at #{size&.first || 1280} px the name and country sit under the window, the handle under the picture" do
      use_phone_viewport(width: size[0], height: size[1]) if size
      visit profile_path(@user.handle)

      places = page.evaluate_script(PLACES)
      assert_operator places["nameGap"], :>=, 4, "the name runs into the window"
      assert_operator places["nameGap"], :<=, 16, "the name sits far under the window"
      assert places["countryUnderName"], "the country is not right under the name"
      assert_equal 0, places["handleUnderPicture"][0], "the handle does not start under the picture"
      assert_includes 0..12, places["handleUnderPicture"][1], "the handle is not right under the picture"
      assert_equal 0, places["countsOnHandleRow"], "the follower counts are not on the handle's row"
      right, top = places["linkInCorner"]
      assert_includes 10..16, right, "the Organizer page link is not at the window's right edge"
      assert_includes 10..16, top, "the Organizer page link is not at the window's top edge"
      assert_not places["sideways"]
    end
  end

  test "without a banner the Organizer page link stays under the name, beside the counts" do
    @user.banner.purge
    visit profile_path(@user.handle)

    assert_selector "[data-profile-foot] a[data-profile-organizer]"
    assert_no_selector ".pf-banner"
  end
end
