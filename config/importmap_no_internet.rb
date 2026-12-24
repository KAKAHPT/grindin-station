# frozen_string_literal: true

# The scripts of the emergency page (/no-internet/), in a map of its own (NoInternet.importmap) so that no other page of
# the site carries a word of it. The tournament rules in Ruby, in the browser; ruby_wasi is vendored
# (vendor/javascript/no_internet, licences there).
pin "no_internet/engine"
pin "no_internet/ruby_wasi"
