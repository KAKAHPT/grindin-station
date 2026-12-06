# frozen_string_literal: true

require "test_helper"

class CommanderCardTest < ActiveSupport::TestCase
  setup do
    ["Tymna the Weaver", "Kraum, Ludevic's Opus", "Thrasios, Triton Hero", "Atraxa, Praetors' Voice",
     "Lim-Dûl's Vault Keeper", "Rograkh, Son of Rohgahh"].each { |name| CommanderCard.create!(name: name) }
  end

  test "a name is found whatever its capitals, accents or spaces" do
    assert_equal "Tymna the Weaver", CommanderCard.canonical(" TYMNA  the weaver ")
    assert_equal "Lim-Dûl's Vault Keeper", CommanderCard.canonical("lim-dul's vault keeper")
    assert_nil CommanderCard.canonical("Tymna")
    assert_nil CommanderCard.canonical("")
  end

  test "suggestions start with the typed letters, then names that contain them" do
    assert_equal ["Thrasios, Triton Hero", "Tymna the Weaver"], CommanderCard.suggest("th")
    assert_equal ["Tymna the Weaver"], CommanderCard.suggest("TYM")
    assert_equal [], CommanderCard.suggest("k")
    assert_equal [], CommanderCard.suggest("%%")
    assert_equal [], CommanderCard.suggest("zzz")
  end

  test "never more than eight suggestions" do
    10.times { |n| CommanderCard.create!(name: "Zed Card #{n}") }
    assert_equal 8, CommanderCard.suggest("zed").size
  end
end
