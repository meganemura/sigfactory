# frozen_string_literal: true

require "fileutils"
require "json"
require "open3"
require "rbconfig"
require "tmpdir"

bin = File.expand_path("../../../bin", __dir__)
# Inspect the index after the checker has asked for it, including
# overloads reached through an alias in a different declaration.
runner = <<~'RUBY'
  module DraftWatch
    module Incremental
      prepend Module.new {
        private
        def declared_overloads
          index = super
          unless @recorded
            @recorded = true
            types = index.of("::Pair#pick")&.map(&:returns)
            File.open(ENV.fetch("INDEX_LOG"), "a") do |log|
              log.puts JSON.generate([Process.pid, index.object_id, types])
            end
          end
          index
        end
      }
    end
  end
  load ARGV.shift
RUBY

Dir.mktmpdir do |dir|
  root = File.join(dir, "project")
  FileUtils.mkdir_p(root)
  Dir.chdir(root) do
    FileUtils.mkdir_p(%w[app sig/sigfactory sig/hand])
    File.write("Steepfile", "target :app do\n check 'app'\n signature 'sig'\nend\n")
    File.write("app/probe.rb", "class Probe; def run(x) = Pair.new.pick(x); end\n")
    File.write("sig/sigfactory/probe.rbs", <<~RBS)
      class Probe
        def run: (untyped) -> String
      end
      class Pair
        alias pick choose
      end
    RBS
    log = File.join(dir, "index")
    env = { "INDEX_LOG" => log, "CHECK_HAND_STEEP" => "1", "CHECK_HAND_OVERLOADS" => "1" }
    seen = []
    IO.popen([env, RbConfig.ruby, "-e", runner, "#{bin}/check-hand-watch"], "r+") do |worker|
      %w[String Symbol Symbol String].each_with_index do |type, i|
        file = "sig/hand/pair.rbs"
        File.rename(file, "sig/hand/moved.rbs") if i == 2
        file = "sig/hand/moved.rbs" if i >= 2
        File.write(file, "class Pair\n def choose: (Integer) -> String\n           | (String) -> #{type}\nend\n")
        worker.puts "check"
        actual = JSON.parse(worker.gets || abort("worker stopped"))
        out, err, status = Open3.capture3(RbConfig.ruby, "#{bin}/check-hand")
        abort "different result at #{i}" unless actual == { "stdout" => out, "stderr" => err, "status" => status.exitstatus }
        rows = File.readlines(log)
        abort "missing index lookup" unless rows.size == i + 1
        pid, id, types = JSON.parse(rows.last)
        abort "stale alias at #{i}: #{types.inspect}" unless types == ["String", type]
        seen << [pid, id]
      end
      worker.puts "quit"
    end
    abort "index was rebuilt" unless seen.uniq.one?
    puts "Four matching checks including an alias, same-length edits and a rename."
  end
end
