# frozen_string_literal: true

module NoInternet
  # The emergency page at /no-internet/: an empty shell, the same for everybody, with nothing of any event or person in
  # it, so the browser can keep it. What it shows comes from what the computer has (app/javascript/no_internet/store.js)
  # and, while there is internet, from EventsController. worker: the page's own service worker, which gives the page
  # back when there is no internet. With the module off there is no page, and the same script removes what the computers
  # kept (NoInternet.page?).
  # Links to it carry the event after a # and are full page loads (data-turbo="false"): the rule for scripts below
  # belongs to the page that is loaded.
  class PagesController < ApplicationController
    allow_unauthenticated_access
    skip_forgery_protection only: :worker # a script asked for by the browser, with nothing private in it

    # Ruby in the browser is WebAssembly; JavaScript from text stays refused.
    content_security_policy(only: :show) { |policy| policy.script_src :self, :wasm_unsafe_eval }

    layout "no_internet"

    # The page's address has a last / (the router has taken it off request.path).
    def show
      return redirect_to("/no-internet/") if request.original_fullpath.match?(%r{\A/no-internet(\?|\z)})

      response.headers["Cache-Control"] = "no-store"
      @page = Page.new(helpers)
    end

    def worker
      response.headers["Cache-Control"] = "no-cache"
      # Its reach: /no-internet too, as people type it.
      response.headers["Service-Worker-Allowed"] = "/no-internet"
      render template: "no_internet/pages/worker", formats: :js, layout: false, content_type: "text/javascript"
    end
  end
end
