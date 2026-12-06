# frozen_string_literal: true

require "test_helper"

# The search box of every filter bar shows only "Search" (owner, 2026-12-06): the longer hints ("Search an event or
# address…") were cut off on a phone. The longer hint stays as the box's accessible name.
class FilterSearchPlaceholderTest < ActionDispatch::IntegrationTest
  {
    "/events" => "Search an event or address…",
    "/circuits" => "Search a circuit…",
    "/organizers" => "Search organizers",
    "/rankings" => "Search a player or team…"
  }.each do |path, hint|
    test "#{path}: the filter bar's search says only Search" do
      get path

      assert_response :success
      assert_select "form[data-filter-bar] input[type=search][placeholder=?][aria-label=?]", "Search", hint
    end
  end

  test "in Portuguese it says Pesquisar" do
    get "/events", params: { locale: "pt" }

    assert_select "form[data-filter-bar] input[type=search][placeholder=?]", "Pesquisar"
  end
end
