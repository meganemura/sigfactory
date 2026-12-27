# frozen_string_literal: true

require "fileutils"
require "json"
require "open3"
require "rbconfig"
require "tmpdir"

bin = File.expand_path("../../../bin", __dir__)
# Compare every intermediate listing, even when different inputs would
# happen to give the same final diagnostic.
wrapper = <<~'RUBY'
  module DraftWatch
    module Incremental
      prepend Module.new {
        private
        def signature_files
          files = super
          begin
            ENV["CHECK_HAND_MIRROR_LIST"] = "0"
            reference = super
          ensure
            ENV["CHECK_HAND_MIRROR_LIST"] = "1"
          end
          File.open(ENV.fetch("LIST_LOG"), "a") { |f| f.puts(files == reference ? "same" : "different") }
          files
        end
      }
    end
  end
  load ARGV.shift
RUBY

Dir.mktmpdir do |dir|
  root = File.join(dir, "root")
  FileUtils.mkdir_p(root)
  Dir.chdir(root) do
    FileUtils.mkdir_p(%w[app test sig/hand sig/sigfactory/_tests sig/sigfactory/sub other])
    File.write("sig/hand/box.rbs", "class Box\n  def size: () -> Integer\nend\n")
    File.write("sig/sigfactory/sub/box.rbs", "class Box\nend\n")
    File.write("sig/sigfactory/_tests/test.rbs", "class ExampleTest\nend\n")
    File.write("other/a.rbs", "class Other\nend\n")
    File.write("app/box.rb", "class Box; def size = 1; end\n")
    File.write("test/box_test.rb", "Box.new.size; [1].first\n")
    log = File.join(dir, "lists")
    env = { "LIST_LOG" => log, "CHECK_HAND_MIRROR_LIST" => "1", "CHECK_HAND_STEEP" => "1" }
    ["'sig'", "'./sig/'", "'sig', 'sig/hand'", "'sig', 'other'", "'sig/**/*.rbs'"].each do |paths|
      File.write("Steepfile", "target :app do\n  check 'app'\n  signature #{paths}\nend\n")
      before = File.size?(log).to_i
      IO.popen([env, RbConfig.ruby, "-e", wrapper, "#{bin}/check-hand-watch"], "r+") do |worker|
        worker.puts "check"
        actual = JSON.parse(worker.gets || abort("worker stopped"))
        worker.puts "quit"
        out, err, status = Open3.capture3(RbConfig.ruby, "#{bin}/check-hand")
        abort "mismatch for #{paths}" unless actual == { "stdout" => out, "stderr" => err, "status" => status.exitstatus }
      end
      abort "listing not exercised for #{paths}" unless File.size?(log).to_i > before
    end
    rows = File.readlines(log, chomp: true)
    abort "listing mismatch" unless rows.all? { _1 == "same" }
    puts "#{rows.size} matching lists and five matching checks."
  end
end
