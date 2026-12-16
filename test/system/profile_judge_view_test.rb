# frozen_string_literal: true

require "application_system_test_case"

# The Player | Judge switch sits in the banner's top-left corner and opens the judge view; on a phone the penalties
# are one under the other, inside the screen (judge profile phase 1, 2026-12-09; rows since the new look, 2026-12-16).
class ProfileJudgeViewSystemTest < ApplicationSystemTestCase
  setup do
    @judge = User.create!(name: "Alfie Judge", handle: "alfie", email_address: "alfie@example.com",
                          password: "password123", visibility: "public", judge_since: 1.year.ago,
                          judge_kind: "community", judge_public: true)
    @judge.banner.attach(io: file_fixture("cover2.jpg").open, filename: "cover2.jpg", content_type: "image/jpeg")
  end

  test "on a computer the switch sits in the banner's top-left and opens the judge view" do
    visit profile_path("alfie")
    assert_switch_in_corner
    within("[data-judge-switch]") { click_on I18n.t("profiles.judge.switch.judge") }
    assert_selector "[data-judge-band]"
  end

  test "on a phone the switch sits in the corner too and the penalties go one under the other" do
    use_phone_viewport
    visit profile_path("alfie")
    assert_switch_in_corner
    within("[data-judge-switch]") { click_on I18n.t("profiles.judge.switch.judge") }
    assert_selector "[data-judge-band]"
    rows = page.evaluate_script(<<~JS)
      [...document.querySelectorAll("[data-penalty-card]")].map((row) => {
        const box = row.getBoundingClientRect();
        return [Math.round(box.top), Math.round(box.right)];
      })
    JS
    tops = rows.map(&:first)
    assert_equal tops.sort, tops
    assert_equal 4, tops.uniq.size, "each penalty on its own row"
    assert rows.all? { |(_, right)| right <= 390 }, "every penalty inside the screen"
  end

  private

  def assert_switch_in_corner
    inside = page.evaluate_script(<<~JS)
      (() => {
        const banner = document.querySelector(".pf-banner").getBoundingClientRect();
        const pill = document.querySelector("[data-judge-switch]").getBoundingClientRect();
        return pill.left >= banner.left && pill.top >= banner.top &&
          pill.left < banner.left + banner.width / 2 && pill.top < banner.top + banner.height / 2;
      })()
    JS
    assert inside, "the Player | Judge switch should sit in the banner's top-left quarter"
  end
end
