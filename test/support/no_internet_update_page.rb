# frozen_string_literal: true

require_relative "no_internet_event"

# The update screen (app/javascript/no_internet/update) alone in a page of the site's own, against the real addresses:
# a computer without internet (NoInternetComputer) stands in for what the emergency page keeps.
module NoInternetUpdatePage
  include ActiveJob::TestHelper
  include NoInternetEvent

  # window.outcomes: what the screen told the page. window.asked: every question to the site.
  MOUNT = <<~JS
    const [files, styles, texts, language, parcel, state, held, done] = arguments
    const add = (tag, attributes) => document.head.append(Object.assign(document.createElement(tag), attributes))
    document.documentElement.lang = language
    add("script", { type: "importmap", textContent: files })
    const styled = styles.map((href) => new Promise((resolve) => add("link", { rel: "stylesheet", href, onload: resolve })))
    document.body.className = "bg-ground text-ink font-body antialiased p-6"
    document.body.innerHTML = '<div id="update"></div>'
    window.outcomes = []
    window.asked = []
    window.parcel = parcel
    // A file saved: not in the downloads of whoever runs the tests.
    window.saved = []
    const { click } = HTMLAnchorElement.prototype
    HTMLAnchorElement.prototype.click = function () { this.download ? saved.push(this.download) : click.call(this) }
    const { fetch } = window
    window.fetch = (address, options) => {
      asked.push([options.method, address])
      return window.cut?.(options.method, address) ? Promise.reject(new TypeError("Failed to fetch")) : fetch(address, options)
    }
    const run = async () => {
      const { mountUpdate } = await import("no_internet/update/update")
      const { updateTexts } = await import("no_internet/words")
      await Promise.all(styled)
      window.kept = { name: "Friday", round: 1, copy: {}, hold: held && { number: 1 } }
      const store = {
        id: parcel.log.event_id, body: async () => window.parcel, kept: async () => window.kept, read: async () => window.kept,
        change: async (facts) => { Object.assign(window.kept, facts) }, remove: async () => { window.kept = null }
      }
      const engine = state && { state: async () => ({ ok: true, state, fingerprint: parcel.log.end }) }
      const words = updateTexts({ update: JSON.parse(texts), errors: {} })
      window.mount = () => { window.stop = mountUpdate(document.getElementById("update"), { store, engine, texts: words, onDone: (one) => outcomes.push(one) }) }
      window.mount()
    }
    run().then(() => done(null), (error) => done(String(error)))
  JS

  # The page's form tokens are asked for as on the real site.
  def self.included(base)
    base.setup do
      @forgery = ActionController::Base.allow_forgery_protection
      ActionController::Base.allow_forgery_protection = true
    end
    base.teardown { ActionController::Base.allow_forgery_protection = @forgery }
  end

  private

  # computer: { body:, state: } (played_here).
  def open_update(computer, locale: :en, held: false, engine: true)
    helpers = ActionController::Base.helpers
    visit helpers.asset_path("no_internet/LICENSE-ruby.wasm.txt")
    files = NoInternet.importmap.to_json(resolver: helpers)
    styles = %w[tailwind.css fonts.css no_internet.css].map { |file| helpers.asset_path(file) }
    texts = I18n.t("no_internet.update", locale: locale).to_json
    failed =
      using_wait_time(30) do
        page.evaluate_async_script(MOUNT, files, styles, texts, locale, computer[:body], (computer[:state] if engine),
                                   held)
      end
    assert_nil failed
  end

  def played_here(event, seed: 1, limit: 10_000, **)
    computer = NoInternetComputer.new(event, seed: seed, **)
    computer.play(limit: limit)
    yield computer if block_given?
    { body: computer.body, state: computer.state }
  ensure
    computer&.off!
  end

  # The job queue's turn: until then the site says it is working.
  def site_works = perform_enqueued_jobs(only: NoInternet::UpdateJob)

  # Waits for the screen; working on the way.
  def see(name)
    assert_selector "#update[data-update='#{name}']"
  end

  def see_after_work(name)
    20.times do
      site_works
      return if page.has_selector?("#update[data-update='#{name}']", wait: 1)
    end
    see(name)
  end

  # The site cannot be reached: everything, or the questions the function (JavaScript) answers true to.
  def cut_line(which = "() => true") = page.execute_script("window.cut = #{which}")
  def line_back = page.execute_script("window.cut = null; window.dispatchEvent(new Event('online'))")

  # The site hears the next question of this kind, but its answer is lost on the way.
  def lose_the_next_answer(method)
    page.execute_script(<<~JS, method)
      const [method] = arguments
      const asking = window.fetch
      window.fetch = async (address, options) => {
        const answer = await asking(address, options)
        if (options.method === method) { window.fetch = asking; throw new TypeError("Failed to fetch") }
        return answer
      }
    JS
  end

  def again = page.execute_script("window.stop(); window.kept ??= {}; window.mount()")
  def outcomes = page.evaluate_script("window.outcomes")
end
