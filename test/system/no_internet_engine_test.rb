# frozen_string_literal: true

require "application_system_test_case"
require_relative "../offline/afternoon"

# app/javascript/no_internet/engine.js in a real browser: ruby.wasm answers word for word as Ruby does, under the
# emergency page's rule for scripts, and a Ruby that breaks is replaced with the tournament as it was.
class NoInternetEngineTest < ApplicationSystemTestCase
  # The page's rule: its own files and WebAssembly, never JavaScript from text.
  POLICY = "script-src 'self' 'wasm-unsafe-eval'"
  LOAD = <<~JS
    const [engineUrl, wasmUrl, bundle, copy, actions, done] = arguments
    const run = async () => {
      const { Engine } = await import(engineUrl)
      const engine = await Engine.load({ wasmUrl, bundle })
      const answers = [await engine.open(copy)]
      // Asked at once, answered in order.
      answers.push(...await Promise.all(actions.map((action) => engine.act(action))))
      let evalWorks = true
      try { new Function("return 1")() } catch { evalWorks = false }
      return { answers, state: await engine.state(), data: await engine.data(), evalWorks }
    }
    run().then(done, (error) => done({ failed: String(error) }))
  JS

  setup do
    @afternoon = Offline::Afternoon.new(7, organizer: event_organizers(:standard_organizer), players: 13,
                                           pairing_mode: "swiss", uneven_field: "byes", top_cut_size: 10,
                                           rates: { swap: 0, fix: 0, time: 0, penalty: 0 }).play!
    @copy = @afternoon.copies[0]
    @actions = @afternoon.actions
  end

  test "in the browser every answer is the one Ruby gives" do
    seen = run_in_page(@actions)
    calls = [{ open: { copy: @copy } }, *@actions.map { |action| { act: action } }]

    assert_equal Offline::Laptop.answers(calls), seen["answers"]
    assert_equal seen["answers"].last["state"], seen["state"]["state"]
    assert_equal NoInternet::Fingerprint.data(@afternoon.tournament), seen["data"]["data"]
    assert_not seen["evalWorks"], "the page's rule was not in force"
  end

  test "a Ruby that stops for good is replaced, with the tournament as it was" do
    bundle = JSON.parse(NoInternet::Bundle.text)
    bundle["engine"].sub!("    def do_drop(action)\n", "    def do_drop(action)\n      exit!(1)\n")
    publish = { do: "publish", round: 1, at: "2026-12-24T15:00:00.000Z" }
    drop = { do: "drop", player: @copy["participants"][0]["id"] }
    answers = run_in_page([publish, drop], JSON.generate(bundle))["answers"]

    assert_equal [true, true, false], answers.pluck("ok")
    assert_equal "fault", answers.last["error"]
    assert_equal answers[1].slice("state", "fingerprint"), answers[2].slice("state", "fingerprint")
  end

  private

  # An empty document of the site's own, with the import map and the rule the emergency page has.
  def run_in_page(actions, bundle = NoInternet::Bundle.text) # rubocop:disable Metrics
    visit asset("no_internet/LICENSE-ruby.wasm.txt")
    files = NoInternet.importmap.to_json(resolver: ActionController::Base.helpers)
    page.execute_script(<<~JS, files, POLICY)
      const add = (tag, attributes) => document.head.append(Object.assign(document.createElement(tag), attributes))
      add("script", { type: "importmap", textContent: arguments[0] })
      add("meta", { httpEquiv: "Content-Security-Policy", content: arguments[1] })
    JS
    program = [asset("no_internet/engine.js"), asset("no_internet/ruby.wasm"), bundle]
    # Capybara gives a script the time it gives any wait, whatever the browser was told: too short on a busy machine.
    seen = using_wait_time(60) { page.evaluate_async_script(LOAD, *program, @copy, actions) }
    assert_nil seen["failed"]
    seen
  end

  def asset(path) = ActionController::Base.helpers.asset_path(path)
end
