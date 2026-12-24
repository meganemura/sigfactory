# frozen_string_literal: true

# Runs each form of shop_forms.rb in a copy of an app of its own: what Ruby gives, and what sigfactory writes with
# SIGFACTORY_READ_BODIES=1 and without. APP is a copy of test/fixture/shop with its bundle settings and a database.
#
#   APP=<shop> CHECKOUT=<sigfactory> bundle exec ruby shop_run.rb [--only WORD]
#
# FORMS names another file of forms.
require "json"
require "tmpdir"
require "fileutils"
require "open3"
checkout, app = ENV.fetch("CHECKOUT"), ENV.fetch("APP")
only = ARGV.include?("--only") ? ARGV[ARGV.index("--only") + 1] : nil
queue = Queue.new
eval(File.read(ENV.fetch("FORMS", "#{__dir__}/shop_forms.rb"))).each { queue << _1 if only.nil? || _1[0].match?(only) } # rubocop:disable Security/Eval
queue.close
plain = ENV.keys.grep(/\ABUNDLE|RUBYOPT|RUBYLIB/).to_h { [_1, nil] }.merge("RAILS_ENV" => "development")
type = lambda do |dir, target, on|
  FileUtils.rm_f("#{dir}/.sigfactory/results.json")
  Open3.capture2e({ "SIGFACTORY_READ_BODIES" => ("1" if on) }, "ruby", "-W0", "-I#{checkout}/lib", "#{checkout}/exe/sigfactory", "rbs", chdir: dir)
  owner, side, name = target.match(/\A(.*?)([#.])([^#.]+)\z/).captures
  row = JSON.parse(File.read("#{dir}/.sigfactory/results.json"))["methods"].find { _1["owner"] == "::#{owner}" && _1["name"] == name && _1["singleton"] == (side == ".") }
  row ? row["type"] || "untyped" : "no row"
end
Array.new(3) do
  Thread.new do
    while (name, files, expression, target = queue.pop)
      Dir.mktmpdir do |dir|
        FileUtils.cp_r("#{app}/.", dir)
        File.write("#{dir}/config/sigfactory.rb", "\nSigfactory.infer_types = true\n", mode: "a")
        files.each { |path, text| FileUtils.mkdir_p(File.dirname("#{dir}/#{path}")) && File.write("#{dir}/#{path}", text) }
        real, = Open3.capture2e(plain, "bin/rails", "runner", "v = (#{expression}); puts \"\\nREAL \#{v.class}\"", chdir: dir)
        puts "#{name.ljust(56)} | real #{real[/^REAL (.*)/, 1] || "error"} | on #{type[dir, target, true]} | off #{type[dir, target, false]}"
      end
    end
  end
end.each(&:join)
