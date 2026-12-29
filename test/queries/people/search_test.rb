# frozen_string_literal: true

require "test_helper"

module People
  class SearchTest < ActiveSupport::TestCase
    setup do
      @people =
        ["Pedro Albuquerque", "Pedro Alves", "Inês Carvalho", "Ademar Souto", "Marta Sousa",
         "Łukasz Ødegård"].index_with { |name| person(name) }
    end

    def person(name, **)
      User.create!(name: name, email_address: "#{SecureRandom.hex(4)}@example.org", password: "password123", **)
    end

    def found(text) = Search.call(User.where(id: @people.values), text).map(&:name)

    test "the letters typed so far find the name, the first name first, then the surname, then the middle of a word" do
      assert_equal ["Pedro Albuquerque", "Pedro Alves"], found("ped")
      assert_equal ["Marta Sousa", "Ademar Souto"], found("mar")
      assert_equal ["Marta Sousa", "Ademar Souto"], found("sou").sort.reverse
    end

    test "accents, capitals and spaces do not matter, on either side" do
      assert_equal ["Inês Carvalho"], found("  INES ")
      assert_equal ["Inês Carvalho"], found("inês car")
      assert_equal ["Łukasz Ødegård"], found("lukasz odeg")
    end

    test "the words in any order, and the handle with or without the @" do
      assert_equal ["Marta Sousa"], found("sousa marta")
      handle = @people["Pedro Alves"].handle
      assert_equal ["Pedro Alves"], found("@#{handle}")
      assert_equal ["Pedro Alves"], found(handle)
    end

    test "one letter wrong, missing, extra or swapped still finds the person" do
      %w[pedor petro pdro peddro].each { |text| assert_equal ["Pedro Albuquerque", "Pedro Alves"], found(text), text }
      assert_equal ["Pedro Albuquerque"], found("pedro albuqerque")
      assert_equal ["Marta Sousa"], found("matra")
    end

    test "short names with two letters swapped, or another first letter, are found too" do
      @people["John Smith"] = person("John Smith")
      @people["Miguel Reis"] = person("Miguel Reis")
      { "jhon" => "John Smith", "tohn" => "John Smith", "jonh" => "John Smith", "mgiuel" => "Miguel Reis",
        "matra" => "Marta Sousa", "mrata" => "Marta Sousa" }.each do |text, name|
        assert_equal [name], found(text), text
      end
      assert_empty found("j(.n"), "a sign is only itself"
    end

    test "a text no name can have is cut, not counted letter by letter" do
      asked = Search.new(User.all, "ana" * 2500)
      assert_equal Search::MAX_LENGTH, asked.instance_variable_get(:@text).length
    end

    test "names that are only alike are not offered" do
      assert_empty found("mako")
      assert_empty found("zzz")
      assert_empty found("pxxro")
    end

    test "fewer than two letters, and the signs of a pattern, find nobody" do
      ["", " ", "p", "@", "@p", "%%", "__", "\\\\", "a\0b", "%d%"].each do |text|
        assert_empty found(text), text.inspect
      end
    end

    test "six at most" do
      8.times { |n| @people["Rui #{n}"] = person("Rui Teste #{n}") }
      assert_equal 6, found("rui").size
    end

    test "a new name is found at once" do
      @people["Marta Sousa"].update!(name: "Rita Prata", handle: "rita-prata")
      assert_equal ["Rita Prata"], found("prat")
      assert_empty found("marta sousa")
    end
  end
end
