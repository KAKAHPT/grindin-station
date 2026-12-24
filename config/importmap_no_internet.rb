# frozen_string_literal: true

# The scripts of the emergency page (/no-internet/), in a map of its own (NoInternet.importmap) so that no other page of
# the site carries a word of it. The tournament rules in Ruby, in the browser; ruby_wasi is vendored
# (vendor/javascript/no_internet, licences there).
pin "no_internet/engine"
pin "no_internet/ruby_wasi"

# The page (no_internet.js is main.js), each file by name: round_line.js in the same folder is the round page's.
pin "no_internet", to: "no_internet/main.js"
%w[backup desk dom lock ready site store strip watch words].each { |name| pin "no_internet/#{name}" }
pin_all_from "app/javascript/no_internet/screens", under: "no_internet/screens"
# Asked for only when it is time to send; kept by the computer all the same (NoInternet::Page#files).
pin_all_from "app/javascript/no_internet/update", under: "no_internet/update", preload: false
