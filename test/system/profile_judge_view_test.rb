# frozen_string_literal: true

require "application_system_test_case"

# The Player | Judge switch sits in the banner's top-left corner and opens the judge view; on a phone the penalty
# cards go two by two (judge profile phase 1, 2026-12-09).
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

  test "on a phone the switch sits in the corner too and the penalty cards go two by two" do
    use_phone_viewport
    visit profile_path("alfie")
    assert_switch_in_corner
    within("[data-judge-switch]") { click_on I18n.t("profiles.judge.switch.judge") }
    assert_selector "[data-judge-band]"
    tops = page.evaluate_script(<<~JS)
      [...document.querySelectorAll("[data-penalty-card]")].map((card) => Math.round(card.getBoundingClientRect().top))
    JS
    assert_equal tops[0], tops[1]
    assert_operator tops[2], :>, tops[0]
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
