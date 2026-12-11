# frozen_string_literal: true

require "test_helper"

module Euro
  class RoleTest < ActiveSupport::TestCase
    include EuroStaff

    test "a country has one country TO at a time" do
      euro_country_to(users(:player_two), country: "ES")
      second = Role.new(user: users(:player_four), role: "country_to", country: "es",
                        event_organizer: euro_organizer(users(:player_four)))

      assert_not second.valid?
      assert second.errors.added?(:country, :taken)
      assert_predicate euro_country_to(users(:player_four), country: "PT"), :persisted?
    end

    test "a removed country TO leaves the country free" do
      euro_country_to(users(:player_two), country: "ES").update!(removed_at: Time.current)

      assert_predicate euro_country_to(users(:player_four), country: "ES"), :persisted?
      assert_equal [users(:player_four)], Role.active.country_tos.map(&:user)
    end

    test "a regional TO needs a country TO of the same country above" do
      spain = euro_country_to
      orphan = Role.new(user: users(:player_three), role: "regional_to", country: "ES",
                        event_organizer: euro_organizer(users(:player_three)))
      assert_not orphan.valid?
      assert orphan.errors.added?(:parent, :blank)

      abroad = Role.new(user: users(:player_three), role: "regional_to", country: "PT", parent: spain,
                        event_organizer: euro_organizer(users(:player_three)))
      assert_not abroad.valid?
      assert abroad.errors.added?(:parent, :other_country)

      assert_predicate euro_regional_to(users(:player_three), parent: spain), :persisted?
    end

    test "a country or regional TO needs an organizer account, a Final TO does not" do
      plain = Role.new(user: users(:player_five), role: "country_to", country: "FR")

      assert_not plain.valid?
      assert plain.errors.added?(:event_organizer, :blank)
      assert_predicate euro_final_to(users(:player_five)), :persisted?
    end

    test "the same role is not given twice, an unknown role or country is refused" do
      euro_final_to(users(:player_one))

      assert_not Role.new(user: users(:player_one), role: "final_to").valid?
      assert_not Role.new(user: users(:player_six), role: "representative").valid?
      assert_not Role.new(user: users(:player_six), role: "country_to", country: "Spain",
                          event_organizer: euro_organizer(users(:player_six))).valid?
    end

    test "a person's roles come highest first and each has a label" do
      user = users(:player_two)
      country = euro_country_to(user, country: "ES")
      final = euro_final_to(user)

      assert_equal [final, country], Role.for(user)
      assert_equal [], Role.for(nil)
      assert_equal "Country Host TO", final.label
      assert_equal "Country TO · Spain", country.label
      assert_equal "Regional TO · Catalunya", euro_regional_to(users(:player_three), parent: country).label
    end
  end
end
