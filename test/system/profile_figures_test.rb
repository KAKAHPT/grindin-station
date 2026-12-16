# frozen_string_literal: true

require "application_system_test_case"

# Owner's design of 2026-12-16 (mock "perfil-feitos"): under the name, events, W-L-D, win rate and conversion in one
# row with the label beside the number (two by two on phones, the label under it), then wins, top 4 and other cuts in
# one row. Nothing wraps or is cut, nothing scrolls sideways, on phones and computers, in the three languages.
class ProfileFiguresTest < ApplicationSystemTestCase
  SIZES = [[nil, :en], [[1024, 768], :pt], [[390, 844], :en], [[360, 780], :es]].freeze
  # The longest values the figures can show (the profile events controller writes them as filters change).
  LONGEST = <<~JS
    document.querySelector("[data-stat=record]").textContent = "123-145-67";
    document.querySelector("[data-stat=conversion]").textContent = "100%";
    document.querySelector("[data-ach=wins]").textContent = "99";
  JS
  LOOK = <<~JS
    (() => {
      const box = (el) => el.getBoundingClientRect();
      const oneLine = (el) => box(el).height < parseFloat(getComputedStyle(el).lineHeight) * 1.5;
      const figures = document.querySelector("[data-profile-summary]");
      const card = document.querySelector(".pf-card");
      return {
        stats: [...figures.querySelectorAll("[data-stat]")].map((value) => {
          const label = value.parentElement.querySelector("span");
          return { top: Math.round(box(value).top), valueRight: box(value).right, labelLeft: box(label).left,
                   valueBottom: box(value).bottom, labelTop: box(label).top, one: oneLine(value) && oneLine(label) };
        }),
        medals: [...figures.querySelectorAll(".pf-ach")].map((m) => ({
          top: Math.round(box(m).top), one: [...m.querySelectorAll("b, span")].every(oneLine) })),
        inside: box(figures).right <= box(card).right + 0.5,
        sideways: document.documentElement.scrollWidth > window.innerWidth
      };
    })()
  JS

  setup do
    @user = User.create!(name: "Rita Grind", handle: "rita", email_address: "rita@example.com", password: "password123")
    [[Date.new(2026, 10, 10), 1], [Date.new(2027, 2, 12), 3]].each { |date, place| finished_tournament(date, place) }
  end

  test "four figures in a row (two by two on phones), the medals in one row" do
    SIZES.each do |size, locale|
      use_phone_viewport(width: size[0], height: size[1]) if size
      visit profile_path("rita", locale: locale)
      page.execute_script(LONGEST)
      where = size ? "#{size[0]} px #{locale}" : "computer"
      look = page.evaluate_script(LOOK)
      phone = size && size[0] < 640

      assert_equal 4, look["stats"].size
      assert_equal (phone ? 2 : 1), look["stats"].pluck("top").uniq.size, "figures per row (#{where})"
      look["stats"].each do |stat|
        assert stat["one"], "a figure wraps (#{where})"
        if phone
          assert_operator stat["labelTop"], :>=, stat["valueBottom"] - 2, "a label is not under its number (#{where})"
        else
          assert_operator stat["labelLeft"], :>, stat["valueRight"], "a label is not beside its number (#{where})"
        end
      end
      assert_equal 3, look["medals"].size
      assert_equal 1, look["medals"].pluck("top").uniq.size, "the medals are not in one row (#{where})"
      assert(look["medals"].all? { |m| m["one"] }, "a medal's number or name wraps (#{where})")
      assert look["inside"], "the figures leave the card (#{where})"
      assert_not look["sideways"], "the page scrolls sideways (#{where})"
    end
  end

  private

  def finished_tournament(date, place)
    event = TournamentBuilder.build(players: 3, organizer: event_organizers(:standard_organizer), state: :swiss)
    me = event.event_participants.create!(player: @user.player, accepted_terms: true,
                                          commander: "Kinnan, Bonder Prodigy")
    event.update_columns(start_time: date.to_time.change(hour: 14), swiss_rounds_count: 1, top_cut_size: 0) # rubocop:disable Rails/SkipsModelValidations
    event.rounds.create!(type: SwissRound, number: 1)
    TournamentBuilder.play_round!(event, winners: { 1 => :draw })
    me.update_columns(final_position: place) # rubocop:disable Rails/SkipsModelValidations
    event.update_column(:state, :finished) # rubocop:disable Rails/SkipsModelValidations
  end
end
