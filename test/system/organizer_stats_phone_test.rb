# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-07: on a phone the organizer's figures are split: Events and Circuits on the left, Followers apart
# on the right, all three plain, each number centred over its word.
class OrganizerStatsPhoneTest < ApplicationSystemTestCase
  # Where the three figures sit, whether each number is centred over its word and whether Followers is boxed.
  STATS_LAYOUT = <<~JS
    (() => {
      const at = (key) => document.querySelector(`[data-organizer-stats] [data-stat=${key}]`).getBoundingClientRect();
      const row = document.querySelector("[data-organizer-stats]").getBoundingClientRect();
      const [events, circuits, followers] = [at("events"), at("circuits"), at("followers")];
      const centred = ["events", "circuits", "followers"].every((key) => {
        const stat = document.querySelector(`[data-organizer-stats] [data-stat=${key}]`);
        const [dd, dt] = [stat.querySelector("dd"), stat.querySelector("dt")].map((el) => {
          const r = document.createRange(); r.selectNodeContents(el); const b = r.getBoundingClientRect();
          return b.left + b.width / 2;
        });
        return Math.abs(dd - dt) < 2;
      });
      const boxed = getComputedStyle(document.querySelector("[data-stat=followers]")).borderTopWidth !== "0px";
      return { centred, boxed, order: events.left < circuits.left && circuits.right < followers.left,
               apart: followers.left - circuits.right,
               right: row.right - parseFloat(getComputedStyle(document.querySelector("[data-organizer-stats]")).paddingRight) - followers.right };
    })()
  JS

  test "on a phone events and circuits sit on the left and followers apart on the right" do
    user = User.create!(name: "Porto Grinders", email_address: "org-#{SecureRandom.hex(3)}@example.com",
                        password: "password123", handle: "porto-grinders-org")
    EventOrganizer.create!(user: user)
    use_phone_viewport(width: 375, height: 812)
    visit organizer_profile_path("porto-grinders-org")
    assert_selector "[data-organizer-stats] [data-stat=followers]"

    box = page.evaluate_script(STATS_LAYOUT)
    assert box["order"], "not Events, Circuits, then Followers"
    assert box["centred"], "a number is not centred over its word"
    assert_not box["boxed"], "Followers sits in a box"
    assert_operator box["apart"], :>=, 40, "Followers is not set apart"
    assert_operator box["right"], :<=, 4, "Followers is not on the right"
  end

  # Owner, 2026-12-07: under the figures (Follow, the text, the links) the card darkens softly towards its bottom.
  test "on a phone the part under the figures fades darker towards the bottom" do
    user = User.create!(name: "Porto Grinders", email_address: "org-#{SecureRandom.hex(3)}@example.com",
                        password: "password123", handle: "porto-grinders-org")
    EventOrganizer.create!(user: user)
    use_phone_viewport(width: 375, height: 812)
    visit organizer_profile_path("porto-grinders-org")
    assert_selector "[data-organizer-stats]"

    tint = page.evaluate_script(<<~JS)
      (() => {
        const after = getComputedStyle(document.querySelector("[data-organizer-stats]"), "::after");
        const alphas = (after.backgroundImage.match(/rgba([^)]*)/g) || []).map((c) => Number(c.match(/[0-9.]+/g)[3]));
        const alpha = alphas[alphas.length - 1] || 0;
        const stats = document.querySelector("[data-organizer-stats]").getBoundingClientRect();
        const follow = document.querySelector("[data-organizer-actions]").getBoundingClientRect();
        return { alpha, below: follow.top >= stats.bottom };
      })()
    JS
    assert_operator tint["alpha"], :>, 0.25, "the bottom does not darken"
    assert_operator tint["alpha"], :<, 0.6, "the bottom is too dark"
    assert tint["below"]
  end
end
