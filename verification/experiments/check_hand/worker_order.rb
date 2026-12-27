# frozen_string_literal: true

require "fileutils"
require "json"
require "open3"
require "rbconfig"
require "tmpdir"

# CI caps scarp at two workers. Files a and z share a worker with either
# one or two workers. A generic call in a consumes a fresh type variable
# whose number can become visible in z's unrelated diagnostic.
ENV["CI"] = "1"
bin = File.expand_path("../../../bin", __dir__)
Dir.mktmpdir do |root|
  Dir.chdir(root) do
    FileUtils.mkdir_p(%w[app sig/hand sig/sigfactory])
    File.write("Steepfile", "target :app do\n  check 'app'\n  signature 'sig'\n  configure_code_diagnostics(Steep::Diagnostic::Ruby.all_error)\nend\n")
    File.write("sig/sigfactory/collector.rbs", "class Collector\n  def collect: (Array[Integer]) -> void\nend\n")
    File.write("sig/sigfactory/helper.rbs", "class Helper\nend\n")
    File.write("app/a.rb", "Helper.new.identity(1)\n")
    File.write("app/m.rb", "nil\n")
    File.write("app/z.rb", <<~RUBY)
      class Collector
        def collect(items)
          items.each_with_object("") do |item, buffer| # @type var buffer: Hash[Integer, String]
            buffer[item] = "value"
          end
        end
      end
    RUBY
    concrete = "(Integer) -> Integer"
    IO.popen([RbConfig.ruby, "#{bin}/check-hand-watch"], "r+") do |worker|
      rows = [concrete, "[X] (X) -> X", concrete].map do |type|
        File.write("sig/hand/helper.rbs", "class Helper\n  def identity: #{type}\nend\n")
        worker.puts "check"
        answer = JSON.parse(worker.gets || abort("worker stopped"))
        out, err, status = Open3.capture3(RbConfig.ruby, "#{bin}/check-hand")
        expected = { "stdout" => out, "stderr" => err, "status" => status.exitstatus }
        abort "worker differs for #{type}" unless answer == expected
        out.lines.grep(/app\/z\.rb/).join
      end
      worker.puts "quit"
      abort "missing diagnostic shift: #{rows.inspect}" unless rows.first == rows.last && rows.first[/U\(\d+\)/] && rows[1][/U\(\d+\)/] && rows.first != rows[1]
      puts "Three matches including the changed diagnostic in the untouched file."
    end
  end
end
