# frozen_string_literal: true

# Be sure to restart your server when you modify this file.

# Browsers compile WebAssembly while it downloads only when it says so (emergency mode, no_internet/ruby.wasm).
Mime::Type.register "application/wasm", :wasm
