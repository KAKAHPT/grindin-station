# frozen_string_literal: true

require "application_system_test_case"

# The profile's events table on a phone: no date or commander column, the date under the event's name, and the
# result and + always inside the card (nothing cut off on the right).
class PlayerProfilePhoneTest < ApplicationSystemTestCase
  setup do
    user = User.create!(name: "Rita Grind", handle: "rita", email_address: "rita@example.com", password: "password123")
    event = TournamentBuilder.build(players: 3, organizer: event_organizers(:standard_organizer), state: :swiss)
    me = event.event_participants.create!(player: user.player, accepted_terms: true,
                                          commander: "Kinnan, Bonder Prodigy")
    event.update_columns(name: "A Long Tournament Name For A Phone", start_time: Time.zone.local(2026, 10, 10, 14), # rubocop:disable Rails/SkipsModelValidations
                         swiss_rounds_count: 1, top_cut_size: 0)
    event.rounds.create!(type: SwissRound, number: 1)
    TournamentBuilder.play_round!(event, winners: { 1 => :draw })
    me.update_columns(final_position: 1) # rubocop:disable Rails/SkipsModelValidations
    event.update_column(:state, :finished) # rubocop:disable Rails/SkipsModelValidations
  end

  test "on a phone the events table fits the screen: date under the name, result and + in view" do
    use_phone_viewport
    visit profile_path("rita")

    within("tr[data-event]") do
      assert_selector "[data-date-inline]", text: "2026-10-10"
      assert_selector "[data-result]", text: "1st"
    end
    assert_no_selector "th", text: /commander/i
    # The table is no wider than its card and the + sits inside it.
    assert page.evaluate_script(<<~JS)
      (() => {
        const table = document.querySelector("[data-profile-events]");
        const card = table.parentElement.getBoundingClientRect();
        const plus = document.querySelector("tr[data-event] button[aria-controls]").getBoundingClientRect();
        return table.scrollWidth <= table.parentElement.clientWidth && plus.right <= card.right;
      })()
    JS
  end
  # Follow and the follower counts sit at the header's right edge on a phone, not under the picture (owner,
  # 2026-12-05).
  test "on a phone Follow and the follower counts are on the right" do
    use_phone_viewport
    visit profile_path("rita")

    gaps = page.evaluate_script(<<~JS)
      (() => {
        const head = document.querySelector(".pf-head").getBoundingClientRect();
        const pad = parseFloat(getComputedStyle(document.querySelector(".pf-head")).paddingRight);
        const button = document.querySelector("[data-follow]").getBoundingClientRect();
        const counts = document.querySelector("[data-follow-counts]").getBoundingClientRect();
        return [Math.round(head.right - pad - button.right), Math.round(head.right - pad - counts.right)];
      })()
    JS
    assert_equal [0, 0], gaps
  end

  # The three achievements, one under the other since option C (2026-12-16): each label on one line and inside its
  # column (es has the longest label, "Victorias").
  [[390, :en], [360, :es]].each do |width, locale|
    test "achievements keep one-line labels, one under the other, at #{width} px (#{locale})" do
      use_phone_viewport(width: width, height: 800)
      visit profile_path("rita", locale: locale)

      tiles = page.evaluate_script(<<~JS)
        [...document.querySelectorAll(".pf-ach")].map((tile) => {
          const label = tile.querySelector("span");
          return { lines: Math.round(label.getBoundingClientRect().height / parseFloat(getComputedStyle(label).lineHeight)),
                   top: Math.round(tile.querySelector("b").getBoundingClientRect().top),
                   height: Math.round(tile.getBoundingClientRect().height),
                   fits: label.getBoundingClientRect().right <= tile.getBoundingClientRect().right - 4 };
        })
      JS
      assert_equal 3, tiles.size
      assert_equal [1, 1, 1], tiles.pluck("lines")
      assert_equal tiles.pluck("top").sort, tiles.pluck("top")
      assert_equal 3, tiles.pluck("top").uniq.size
      assert(tiles.all? { |tile| tile["fits"] }, "a label spills out of its tile")
    end
  end
  # The profile starts well below the top bar: three times the layout's usual 16 px.
  test "the profile starts 48 px under the top bar" do
    use_phone_viewport
    visit profile_path("rita")

    gap = page.evaluate_script(<<~JS)
      document.querySelector("[data-profile-page] > section").getBoundingClientRect().top -
        document.querySelector("[data-topbar]").getBoundingClientRect().bottom
    JS
    assert_in_delta 48, gap, 2
  end
end
