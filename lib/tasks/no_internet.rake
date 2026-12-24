# frozen_string_literal: true

# Emergency mode runs Ruby in the browser. The file (32 MB) comes from npm and never enters git: this puts a link to it
# among the built assets, so Propshaft serves it with a digest like any other (asset_path("no_internet/ruby.wasm")).
namespace :no_internet do
  desc "Links ruby.wasm (npm @ruby/4.0-wasm-wasi) into app/assets/builds"
  task :wasm do # rubocop:disable Rails/RakeEnvironment -- only two paths
    root = File.expand_path("../..", __dir__)
    wasm = File.join(root, "node_modules/@ruby/4.0-wasm-wasi/dist/ruby+stdlib.wasm")
    abort "#{wasm} is missing: run npm ci" unless File.exist?(wasm)

    link = File.join(root, "app/assets/builds/no_internet/ruby.wasm")
    mkdir_p File.dirname(link), verbose: false
    # Relative: the folder may be copied elsewhere with its node_modules.
    ln_sf "../../../../node_modules/@ruby/4.0-wasm-wasi/dist/ruby+stdlib.wasm", link, verbose: false
  end
end

# As tailwindcss-rails does for its CSS; its watcher is what bin/dev starts.
%w[assets:precompile test:prepare tailwindcss:watch].each do |name|
  Rake::Task[name].enhance(["no_internet:wasm"]) if Rake::Task.task_defined?(name)
end
