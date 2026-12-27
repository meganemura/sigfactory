# frozen_string_literal: true

require "fileutils"
require "json"
require "open3"
require "rbconfig"
require "tmpdir"

bin = File.expand_path("../../../bin", __dir__)
# Interrupt the main check after scarp has accepted the extra request.
# The worker exits on status 2 but the same scarp connection survives.
runner = <<~'RUBY'
  module DraftWatch
    class PendingTests
      prepend Module.new {
        def start
          super
          return unless @fiber.alive?
          File.open(ENV.fetch("PAUSES"), "a") { |io| io.puts "paused" }
          raise Sigfactory::ScarpProject::Failed, "injected interruption" if File.readlines(ENV.fetch("PAUSES")).one?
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
    FileUtils.mkdir_p(%w[app test sig/hand sig/sigfactory])
    File.write("Steepfile", "target :app do\n  check 'app'\n  signature 'sig'\nend\n")
    File.write("sig/sigfactory/draw.rbs", "class Draw\nend\n")
    File.write("app/draw.rb", "class Draw; def take(n) = true; end\nDraw.new.take(1)\n")
    hand = "class Draw\n  @count: Integer\n  def take: (Integer) -> bool\nend\n"
    File.write("sig/hand/draw.rbs", hand)
    test = "test/draw_test.rb"
    File.write(test, "[1].sample\n")
    pauses = File.join(dir, "pauses")
    env = { "PAUSES" => pauses, "CHECK_HAND_OVERLAP" => "1", "CHECK_HAND_SERVE" => "1",
            "CHECK_HAND_STEEP" => "1", "CHECK_HAND_TEST_REVIEW" => "1", "CHECK_HAND_FILTER" => "1" }
    IO.popen([env, RbConfig.ruby, "-e", runner, "#{bin}/check-hand-watch"], "r+") do |worker|
      check = lambda do
        worker.puts "check"
        JSON.parse(worker.gets || abort("worker stopped"))
      end
      first = check.call
      abort "no interruption: #{first}" unless first["status"] == 2 && first["stderr"].include?("injected interruption")
      writes = "Draw.new.instance_variable_set(:@count, 'x')\n"
      edits = ["Draw.new.take([1].sample)", "[1].sample", "Draw.new.take(1)", "Draw.new.take([1][2])"]
      edits.shuffle(random: Random.new(1698)).each do |source|
        File.write(test, writes + source + "\n")
        actual = check.call
        out, err, status = Open3.capture3(RbConfig.ruby, "#{bin}/check-hand")
        abort "mismatch: #{actual}" unless actual == { "stdout" => out, "stderr" => err, "status" => status.exitstatus }
        abort "missed test write" unless out.include?("Review instance_variable_set")
      end
      worker.puts "quit"
      abort "pauses: #{File.readlines(pauses).size}" unless File.readlines(pauses).size == 4
      puts "Interrupted request drained and #{edits.size} matching test edits."
    end
  end
end
