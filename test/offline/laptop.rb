# frozen_string_literal: true

require "open3"

module Offline
  # The engine as a laptop has it: NoInternet::Bundle's text in a bare Ruby process, without gems, Rails, this
  # process's memory or its locale. A crash raises, with what the process said.
  module Laptop
    class Crashed < StandardError; end

    # As app/javascript/no_internet/engine.js starts it.
    BOOT = <<~RUBY
      require "json"
      module Offline; BUNDLE = JSON.parse(File.read(ARGV[0], encoding: "UTF-8")); end
      eval(Offline::BUNDLE["engine"], TOPLEVEL_BINDING, "offline/engine.rb")
      $stdin.set_encoding("UTF-8").each_line { |line| $stdout.puts(Offline.call(line)) }
    RUBY

    def self.answers(calls, bundle: NoInternet::Bundle.text)
      Tempfile.create("bundle") do |file|
        file.write(bundle)
        file.flush
        run(["--disable-gems", "-e", BOOT, file.path], calls)
      end
    end

    # The same from the project's folder, without the bundle.
    def self.answers_from_disk(calls) = run(["--disable-gems", Rails.root.join("offline/engine.rb").to_s], calls)

    def self.run(arguments, calls) # rubocop:disable Metrics/AbcSize
      env = { "PATH" => ENV.fetch("PATH"), "HOME" => Dir.home, "LANG" => "C" }
      input = calls.map { |call| "#{JSON.generate(call)}\n" }.join
      out, err, status = Open3.capture3(env, RbConfig.ruby, *arguments, unsetenv_others: true, stdin_data: input)
      answers = out.lines
      raise Crashed, "the engine stopped: #{err[0, 2000]}" unless status.success? && answers.size == calls.size

      answers.map { |line| JSON.parse(line) }
    end
  end
end
