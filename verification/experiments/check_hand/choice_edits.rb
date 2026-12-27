# frozen_string_literal: true

require "fileutils"
require "json"
require "open3"
require "rbconfig"
require "tmpdir"

bin = File.expand_path("../../../bin", __dir__)
Dir.mktmpdir do |root|
  Dir.chdir(root) do
    FileUtils.mkdir_p(%w[app sig/hand sig/sigfactory])
    File.write("Steepfile", "target :app do\n  check 'app'\n  signature 'sig'\nend\n")
    File.write("sig/sigfactory/probe.rbs", "class Probe\n  def run: (untyped) -> Array[String]\nend\nclass Pair\nend\n")
    File.write("app/probe.rb", <<~RUBY)
      class Probe
        def run(ids)
          Pair.new.listed(ids).map { |s| s.upcase }
        end
      end
    RUBY
    IO.popen([RbConfig.ruby, "#{bin}/check-hand-watch"], "r+") do |worker|
      edits = %w[String Integer String] + %w[Symbol String Integer Integer String Symbol].shuffle(random: Random.new(1661))
      rows = edits.map do |type|
        File.write("sig/hand/pair.rbs", <<~RBS)
          class Pair
            def listed: (Integer) -> Array[Integer]
                      | (String) -> Array[#{type}]
          end
        RBS
        worker.puts "check"
        answer = JSON.parse(worker.gets || abort("worker stopped"))
        out, err, status = Open3.capture3(RbConfig.ruby, "#{bin}/check-hand")
        expected = { "stdout" => out, "stderr" => err, "status" => status.exitstatus }
        abort "worker differs for #{type}" unless answer == expected
        out.lines.grep(/app\/probe\.rb/).join
      end
      worker.puts "quit"
      abort "missing diagnostic shift: #{rows.inspect}" unless rows.first == rows[2] && rows.first != rows[1]
      puts "#{edits.size} matches after changing the second overload."
    end
  end
end
