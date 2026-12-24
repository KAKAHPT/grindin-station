# frozen_string_literal: true

require "application_system_test_case"

# The top bar's bell (owner's choice 1 of three, 2026-12-24): the bell alone, with no round button and no glow, its
# count in a small red pill on its corner, a finger's room around it; the bar keeps its places.
class BellLookTest < ApplicationSystemTestCase
  BELL = "[data-notifications-bell]"

  setup do
    @user = users(:player_one)
    @user.update!(password: "password123")
    use_phone_viewport(width: 360, height: 740)
  end

  test "the bell stands alone, 25 px in the same 38 px place, with 44 px for a finger" do
    sign_in_as(@user)
    visit events_path

    bell = look(BELL)
    assert_equal [38, 38], bell["size"]
    assert_equal ["rgba(0, 0, 0, 0)", "0px", "none"], bell.values_at("background", "edge", "shadow")
    assert_equal [25, 25], look("#{BELL} svg")["size"]
    assert_no_selector "#{BELL} [data-unread-count]"
    room = page.evaluate_script(<<~JS)
      (() => {
        const bell = document.querySelector("#{BELL}"), r = bell.getBoundingClientRect();
        const mine = (x, y) => bell.contains(document.elementFromPoint(x, y)) ? 1 : 0;
        let across = 0, down = 0;
        for (let i = -20; i < 60; i++) {
          across += mine(r.left + i + 0.5, r.top + 19);
          down += mine(r.left + 19, r.top + i + 0.5);
        }
        return [across, down];
      })()
    JS
    assert_operator room.min, :>=, 44, "the taps the bell takes, across and down"
  end

  test "the count is a red pill on the bell's corner; past 99 it says 99+ and stays on the screen" do
    sign_in_as(@user)
    { 1 => "1", 12 => "12", 120 => "99+" }.each do |count, text|
      @user.notifications.delete_all
      Notification.insert_all!(Array.new(count) { { user_id: @user.id, kind: "result_contested" } }) # rubocop:disable Rails/SkipsModelValidations
      visit events_path

      assert_selector "#{BELL} [data-unread-count]", exact_text: text
      pill = look("#{BELL} [data-unread-count]")
      assert_equal "rgb(220, 38, 38)", pill["background"]
      assert_equal 18, pill["size"].last
      assert_operator pill["right"], :<=, 360
      assert_operator pill["top"], :>=, 0
      assert_equal [38, 38], look(BELL)["size"]
    end
  end

  private

  def look(selector)
    find(selector)
    page.evaluate_script(<<~JS)
      (() => {
        const el = document.querySelector(#{selector.to_json});
        const s = getComputedStyle(el);
        const r = el.getBoundingClientRect();
        return { size: [Math.round(r.width), Math.round(r.height)], right: r.right, top: r.top,
                 background: s.backgroundColor, edge: s.borderTopWidth, shadow: s.boxShadow };
      })()
    JS
  end
end
