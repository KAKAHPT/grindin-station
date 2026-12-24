# frozen_string_literal: true

require "test_helper"
require_relative "../../support/no_internet_event"

# Whoever does not use emergency mode sees nothing of it.
class NoInternetOtherPagesTest < ActionDispatch::IntegrationTest
  include NoInternetEvent

  teardown { Features.settings = nil }

  test "no page of the site carries its scripts, whether the module is on or off" do
    event = running_event
    sign_in(users(:organizer_user))
    [nil, Features.launch].each do |settings|
      Features.settings = settings
      [root_path, play_event_path(event.slug), organizer_tournament_path(event)].each do |path|
        get path
        assert_response :success
        assert_select "script[type=importmap]", count: 1
        assert_no_match(/no_internet/, css_select("script, link").to_s)
      end
    end
  end

  test "its own map has its scripts and nothing else" do
    map = JSON.parse(NoInternet.importmap.to_json(resolver: ActionController::Base.helpers))

    assert_empty %w[no_internet no_internet/engine no_internet/ruby_wasi no_internet/store] - map["imports"].keys
    assert(map["imports"].keys.all? { |name| name.match?(%r{\Ano_internet(/|\z)}) })
    assert_not_includes map["imports"].keys, "no_internet/round_line" # the round page's own
    assert(map["imports"].values.all? { |path| path.start_with?("/assets/no_internet/") })
  end
end
