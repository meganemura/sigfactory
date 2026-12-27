# frozen_string_literal: true

require "fileutils"
require "json"
require "open3"
require "rbconfig"
require "tmpdir"

bin = File.expand_path("../../../bin", __dir__)
Dir.mktmpdir do |root|
  Dir.chdir(root) do
    FileUtils.mkdir_p(%w[app test sig/hand sig/sigfactory])
    File.write("Steepfile", "target :app do\n  check 'app'\n  signature 'sig'\nend\n")
    File.write("sig/sigfactory/draw.rbs", "class Draw\nend\n")
    File.write("sig/hand/draw.rbs", "class Draw\n  def take: (Integer) -> bool\nend\n")
    File.write("app/draw.rb", "class Draw; def take(n) = true; end\nDraw.new.take(1)\n")
    cases = {
      "[1].take(0).sample" => nil,
      "Draw.new.take([1].take(0).sample)" => "Review Array#sample",
      "Draw.new.take([1][2])" => "Review Array#[]",
      "Draw.new.take({a: 1}[:b])" => "Review Hash#[]",
      "Draw.new.take(1)" => nil,
      "Draw.new.take([1].take(0).last)" => "Review Array#last",
      "x = [1].take(0).sample\nDraw.new.take(x)" => "Review Array#sample",
      "other = [1].sample; Draw.new.take(1)" => nil
    }
    IO.popen([RbConfig.ruby, "#{bin}/check-hand-watch"], "r+") do |worker|
      cases.to_a.shuffle(random: Random.new(1685)).each do |source, expected|
        File.write("test/draw_test.rb", "#{source}\n")
        worker.puts "check"
        actual = JSON.parse(worker.gets || abort("worker stopped"))
        out, err, status = Open3.capture3(RbConfig.ruby, "#{bin}/check-hand")
        abort "mismatch at #{source}" unless actual == { "stdout" => out, "stderr" => err, "status" => status.exitstatus }
        ok = expected ? out.include?(expected) : !out.include?("Review ")
        abort "unexpected baseline for #{source}: #{out}" unless ok
      end
      worker.puts "quit"
      puts "#{cases.size} matches including array and hash argument reviews."
    end
  end
end
