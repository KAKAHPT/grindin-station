# frozen_string_literal: true

require "test_helper"
require_relative "../../support/no_internet_event"

# The emergency page as the site gives it: an empty shell a browser can keep, and its worker.
class NoInternetPagesControllerTest < ActionDispatch::IntegrationTest
  include NoInternetEvent

  teardown { Features.settings = nil }

  test "the page is the same for everybody and says nothing of anyone" do
    get "/no-internet/"
    visitor = contents
    sign_in(users(:organizer_user))
    get "/no-internet/"

    assert_equal visitor, contents
    assert_no_match(/csrf|#{Regexp.escape(users(:organizer_user).name)}/, response.body)
    assert_equal "no-store", response.headers["Cache-Control"]
  end

  test "its rule for scripts lets WebAssembly in, and no other page's does" do
    get "/no-internet/"
    policy = response.headers["Content-Security-Policy"]
    assert_match(/script-src 'self' 'wasm-unsafe-eval' 'nonce-/, policy)
    assert_no_match(/'unsafe-eval'/, policy)

    get "/"
    assert_no_match(/wasm/, response.headers["Content-Security-Policy"])
  end

  test "every file it asks for is in the list a computer keeps, and is there" do
    get "/no-internet/"
    files = page_facts["files"]
    asked = css_select("link[href], script[src]").map { |tag| tag["href"] || tag["src"] }

    assert_empty asked - files
    assert_includes files, page_facts["wasm"]
    assert_equal files.uniq, files
    files.each do |path|
      get path
      assert_response :success, path
    end
  end

  test "another language, or other rules, is another version" do
    get "/no-internet/"
    english = page_facts
    get "/no-internet/", params: { locale: "pt" }

    assert_equal %w[pt en], [page_facts["locale"], english["locale"]]
    assert_not_equal english["version"], page_facts["version"]
    assert_equal NoInternet::Bundle.digest, english["engine"]
  end

  test "without the last slash the worker would not reach it" do
    get "/no-internet"
    assert_redirected_to "/no-internet/"
  end

  test "the worker is a script that is always asked for again" do
    get "/no-internet/worker.js"
    assert_response :success
    assert_equal "text/javascript", response.media_type
    assert_equal "no-cache", response.headers["Cache-Control"]
    assert_equal "/no-internet", response.headers["Service-Worker-Allowed"]
    assert_includes response.body, "const OVER = false"
  end

  test "module off: no page, and a worker that takes it out of the computers, unless one holds an event" do
    Features.settings = Features.launch
    get "/no-internet/"
    assert_response :not_found
    get "/no-internet/worker.js"
    assert_response :success
    assert_includes response.body, "const OVER = true"

    running_event.update_columns(no_internet_held: true) # rubocop:disable Rails/SkipsModelValidations
    get "/no-internet/"
    assert_response :success
    get "/no-internet/worker.js"
    assert_includes response.body, "const OVER = false"
  end

  test "the status says how the last hold ended" do
    event = running_event
    sign_in(users(:organizer_user))
    get no_internet_event_path(event), as: :json
    assert_nil response.parsed_body["ended"]

    NoInternet::Hold.take(event, by: users(:organizer_user), laptop: SecureRandom.uuid)
    NoInternet::Hold.take_back(event, by: users(:organizer_user))
    get no_internet_event_path(event), as: :json
    assert_equal({ "number" => 1, "release_reason" => "taken_back" }, response.parsed_body["ended"])
  end

  private

  def page_facts = JSON.parse(css_select("#ni_page").text)

  # Without the nonce, new each time.
  def contents = response.body.gsub(/nonce="[^"]*"/, "")
end
