# frozen_string_literal: true

require "application_system_test_case"

# A player's links under the name: in sight on the narrowest phone, big enough for a finger, on one line.
class ProfileLinksLookTest < ApplicationSystemTestCase
  setup do
    users(:player_one).update!(name: "Maximiliano Vasconcelos", handle: "maximiliano",
                               links: ProfileLinks::NETWORKS.keys.index_with("maximiliano"))
  end

  test "on phones and on a computer every link is whole, at least 36 px, on one line under the name" do
    [360, 390, 430, 844, 1440].each do |width|
      width < 640 ? use_phone_viewport(width: width) : screen(width)
      visit profile_path("maximiliano")
      assert_selector "[data-profile-link]", count: 4, visible: :visible
      boxes = page.evaluate_script(<<~JS)
        [...document.querySelectorAll("[data-profile-link]")].map((a) => {
          const box = a.getBoundingClientRect(); return [box.left, box.right, box.top, box.height] })
      JS
      assert(boxes.all? { |left, right, _, height| left >= 0 && right <= width && height >= 36 }, "#{width}: #{boxes}")
      assert_equal 1, boxes.map { |box| box[2].round }.uniq.size, "#{width} px"
      line = find("[data-profile-who]").evaluate_script("this.getBoundingClientRect().bottom")
      assert_operator boxes.first[2], :>=, line
    end
  end

  private

  def screen(width)
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride",
                                    width: width, height: 900, deviceScaleFactor: 1, mobile: false)
  end
end
