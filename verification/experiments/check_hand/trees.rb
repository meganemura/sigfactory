# frozen_string_literal: true

require "fileutils"
require "json"
require "open3"
require "rbconfig"
require "tmpdir"

bin = File.expand_path("../../../bin", __dir__)
runner = <<~'RUBY'
  module DraftWatch
    module Incremental
      prepend Module.new {
        private
        def tree(path)
          return super if @trees[path]
          prior = DraftWatch.parsed_trees[path]
          result = super
          if path == "app/read.rb"
            File.open(ENV.fetch("TREE_LOG"), "a") do |log|
              log.puts(prior && prior.last.equal?(result) ? "hit" : "miss")
            end
          end
          result
        end
      }
    end
  end
  load ARGV.shift
RUBY

Dir.mktmpdir do |base|
  root = File.join(base, "project")
  log = File.join(base, "trees")
  FileUtils.mkdir_p(root)
  Dir.chdir(root) do
    FileUtils.mkdir_p(%w[app sig/sigfactory sig/hand])
    File.write("Steepfile", "target :app do\n  check 'app'\n  signature 'sig'\nend\n")
    File.write("sig/sigfactory/box.rbs", "class Box\nend\n")
    path = "app/read.rb"
    File.write(path, "Box.new.item.abs\n")
    stamp = File.mtime(path)
    env = { "CHECK_HAND_STEEP" => "1", "CHECK_HAND_TREES" => "1", "TREE_LOG" => log }
    IO.popen([env, RbConfig.ruby, "-e", runner, "#{bin}/check-hand-watch"], "r+") do |worker|
      rows = %w[Integer String String Integer].map.with_index do |type, index|
        if index == 2
          File.write(path, "Box.new.item.ord\n")
          File.utime(stamp, stamp, path)
        end
        File.write("sig/hand/box.rbs", "class Box\n  def item: () -> #{type}\nend\n")
        worker.puts "check"
        actual = JSON.parse(worker.gets || abort("worker stopped"))
        out, err, status = Open3.capture3(RbConfig.ruby, "#{bin}/check-hand")
        abort "different answer at #{index}" unless actual == { "stdout" => out, "stderr" => err, "status" => status.exitstatus }
        out
      end
      worker.puts "quit"
      abort "missing diagnostic change" unless rows[0] != rows[1] && rows[1] != rows[2]
    end
    events = File.readlines(log, chomp: true)
    abort "unexpected reuse: #{events}" unless events == %w[miss hit miss hit]
    puts "Four matching checks with two parse hits and two misses."
  end
end
