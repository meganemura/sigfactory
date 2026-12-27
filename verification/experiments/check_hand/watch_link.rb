# frozen_string_literal: true

require "tmpdir"
require "open3"
require "fileutils"
require "timeout"
require "rbconfig"

# The watched link and its old target stay in place. Only a middle
# component outside the application is replaced, without a local event.
bin = File.expand_path("../../../bin", __dir__)
Dir.mktmpdir do |dir|
  Dir.chdir(dir) do
    FileUtils.mkdir_p(%w[one two project/app project/sig/hand project/sig/sigfactory])
    File.write("one/use.rb", "Cart.new.take(123)\n")
    File.write("two/use.rb", "Cart.new.take('x')\n")
    File.symlink("one", "live")
    File.symlink("two", "next")
    File.symlink("../../live/use.rb", "project/app/use.rb")
    Dir.chdir("project") do
      File.write("Steepfile", "target :app do\n  check 'app'\n  signature 'sig'\nend\n")
      File.write("app/cart.rb", "class Cart; def take(n) = true; end\n")
      File.write("sig/sigfactory/cart.rbs", "class Cart\nend\n")
      File.write("sig/hand/cart.rbs", "class Cart\n  def take: (Integer) -> bool\nend\n")
      Open3.popen2e(RbConfig.ruby, "#{bin}/check-hand-watch", "--watch") do |_, stream, child|
        begin
          previous = []
          [0, 1].each do |code|
            File.rename("../next", "../live") if code == 1
            lines = Timeout.timeout(code.zero? ? 60 : 15) do
              stream.each_line.take_while { |line| !line.start_with?("Draft exit #{code}.") }
            end
            out, err, status = Open3.capture3(RbConfig.ruby, "#{bin}/check-hand")
            expected = ["Checking draft...\n"] + (out.lines - previous)
            expected.concat((previous - out.lines).map { |line| "Removed: #{line}" })
            expected.concat(err.lines)
            abort "mismatch on exit #{code}" unless lines == expected && status.exitstatus == code
            previous = out.lines
            puts "Matched exit #{code}"
          end
        ensure
          Process.kill("TERM", child.pid) if child.alive?
        end
      end
    end
  end
end
