# frozen_string_literal: true

require "application_system_test_case"

# Owner on a phone, 2026-12-16 (option C of four): the figures above Events per month in two columns. Wins, top 4
# and other cuts on the left, one under the other (mark, number, name on one line); the five figures on the right as
# a list, the name at the left and the value at the right edge. No lines, nothing cut, on phones and computers.
class ProfileFiguresTest < ApplicationSystemTestCase
  SIZES = [[nil, :en], [[1024, 768], :pt], [[390, 844], :en], [[360, 780], :es]].freeze
  # The longest values the band can show (the profile events controller writes them as filters change).
  LONGEST = <<~JS
    document.querySelector("[data-stat=record]").textContent = "123-145-67";
    document.querySelector("[data-stat=conversion]").textContent = "100%";
    document.querySelector("[data-ach=wins]").textContent = "99";
  JS
  LOOK = <<~JS
    (() => {
      const box = (el) => el.getBoundingClientRect();
      const band = document.querySelector("[data-profile-summary]");
      const medals = [...band.querySelectorAll(".pf-ach")];
      const rows = [...band.querySelectorAll("[data-stat]")].map((value) => value.parentElement);
      const list = rows[0].parentElement;
      const oneLine = (el) => box(el).height < parseFloat(getComputedStyle(el).lineHeight) * 1.5;
      return {
        medals: medals.map((m) => ({ top: box(m).top, right: Math.max(...[...m.querySelectorAll("*")].map((el) => box(el).right)),
                                     one: [...m.querySelectorAll("b, span")].every(oneLine) })),
        column: box(medals[0].parentElement).right,
        rows: rows.map((row) => {
          const label = row.querySelector("span"), value = row.querySelector("b");
          return { top: box(row).top, labelRight: box(label).right, valueLeft: box(value).left, valueRight: box(value).right,
                   middle: Math.abs((box(label).top + box(label).bottom) / 2 - (box(value).top + box(value).bottom) / 2),
                   one: oneLine(label) && oneLine(value) };
        }),
        listLeft: box(list).left, listRight: box(list).right - parseFloat(getComputedStyle(list).paddingRight),
        sideways: document.documentElement.scrollWidth > window.innerWidth
      };
    })()
  JS

  setup do
    @user = User.create!(name: "Rita Grind", handle: "rita", email_address: "rita@example.com", password: "password123")
    [[Date.new(2026, 10, 10), 1], [Date.new(2027, 2, 12), 3]].each { |date, place| finished_tournament(date, place) }
  end

  test "medals on the left one under the other, the figures as a list on the right" do
    SIZES.each do |size, locale|
      use_phone_viewport(width: size[0], height: size[1]) if size
      visit profile_path("rita", locale: locale)
      page.execute_script(LONGEST)
      where = size ? "#{size[0]} px #{locale}" : "computer"
      look = page.evaluate_script(LOOK)

      assert_equal 3, look["medals"].size
      tops = look["medals"].pluck("top")
      assert_equal tops.sort, tops, "medals one under the other (#{where})"
      assert_equal 3, tops.uniq.size, "medals one under the other (#{where})"
      assert(look["medals"].all? { |m| m["one"] }, "a medal's number or name wraps (#{where})")
      assert(look["medals"].all? { |m| m["right"] <= look["column"] + 0.5 }, "a medal leaves its column (#{where})")
      assert_operator look["column"], :<, look["listLeft"], "the medals are not left of the figures (#{where})"
      assert_equal 5, look["rows"].size
      assert_equal 5, look["rows"].pluck("top").uniq.size, "the figures are not one under the other (#{where})"
      look["rows"].each do |row|
        assert row["one"], "a figure wraps (#{where})"
        assert_operator row["labelRight"], :<, row["valueLeft"], "a name runs into its value (#{where})"
        assert_in_delta look["listRight"], row["valueRight"], 1, "a value is not at the right edge (#{where})"
        assert_operator row["middle"], :<=, 4, "a name and its value are not on one line (#{where})"
      end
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
