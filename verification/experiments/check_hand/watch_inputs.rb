# frozen_string_literal: true

require "tmpdir"
require "fileutils"
require "open3"
require "timeout"
require "rbconfig"

bin = File.expand_path("../../../bin", __dir__)
Dir.mktmpdir do |dir|
  Dir.chdir(dir) do
    FileUtils.mkdir_p(%w[app bin sig/hand sig/sigfactory])
    File.write("app/cart.rb", "class Cart; def take(n) = true; end\n")
    File.write("sig/sigfactory/cart.rbs", "class Cart\nend\n")
    File.write("sig/hand/cart.rbs", "class Cart\n  def take: (Integer) -> bool\nend\n")
    files = %w[bin/task bin/test.ru bin/Rakefile]
    File.write("Steepfile", "target :app do\n  check 'app', #{files.map(&:inspect).join(', ')}\n  signature 'sig'\nend\n")
    files.each { |path| File.write(path, "Cart.new.take(123)\n") }
    File.link("bin/task", "sig/alias")
    Open3.popen2e(RbConfig.ruby, "#{bin}/check-hand-watch", "--watch") do |_, stream, child|
      begin
        previous = []
        [nil, *files.shuffle(random: Random.new(1661))].each do |path|
          wrong = "Cart.new.take('x')\n"
          case path
          when "bin/task"
            # A write through an alias in a separate directory gives
            # the original directory no event.
            File.write("sig/alias", wrong)
          when "bin/test.ru"
            File.write("sig/staged", wrong)
            File.rename("sig/staged", path)
          when "bin/Rakefile"
            time = File.mtime(path)
            File.write(path, wrong)
            File.utime(time, time, path)
          end
          summary = nil
          lines = Timeout.timeout(30) do
            stream.each_line.take_while do |line|
              summary = line if line.start_with?("Draft exit ")
              !summary
            end
          end
          out, err, status = Open3.capture3(RbConfig.ruby, "#{bin}/check-hand")
          abort "exit mismatch" unless summary == "Draft exit #{status.exitstatus}. No tests or leak analysis.\n"
          expected = ["Checking draft...\n"] + (out.lines - previous)
          expected.concat((previous - out.lines).map { |line| "Removed: #{line}" })
          expected << "No change in draft output.\n" if path && out.lines == previous
          expected.concat(err.empty? ? ["\n"] : err.lines)
          abort [path, lines, expected].inspect unless lines == expected
          abort "missed script" if path == "bin/task" && !(status.exitstatus == 1 && out.include?(path))
          previous = out.lines
          puts "#{path || 'initial'} matched"
        end
      ensure
        Process.kill("TERM", child.pid) if child.alive?
      end
    end
  end
end
