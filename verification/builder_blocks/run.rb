# frozen_string_literal: true

# Runs each form of FORMS in a copy of an app of its own: the class of what Ruby hands `note`, the type sigfactory writes for that parameter, and
# what its check says of the form's files. A form is a name, the files to write, and the expression that runs it.
#
#   APP=<shop with jbuilder> CHECKOUT=<sigfactory> FORMS=forms.rb bundle exec ruby run.rb [WORD]
require "json"
require "tmpdir"
require "fileutils"
require "open3"

CHECKOUT, APP = ENV.fetch("CHECKOUT"), ENV.fetch("APP")
FORMS = eval(File.read(ENV.fetch("FORMS"))) # rubocop:disable Security/Eval
WORK = Queue.new
FORMS.each { WORK << _1 if ARGV.empty? || _1[0].include?(ARGV[0]) }
WORK.close
$stdout.sync = true
PLAIN = ENV.keys.grep(/\ABUNDLE|RUBYOPT|RUBYLIB/).to_h { [_1, nil] }.merge("RAILS_ENV" => "development")
# A builder is a BasicObject, so it cannot say its own class.
SHOWN = "k = ->(v) { ::Object === v ? v.class : (class << v; superclass; end) }; %s; puts %%(\\nREAL ) + $zseen.map { |g| k[g].to_s + (g.is_a?(Array) ? g.map(&k).inspect : %%()) }.uniq.join(%%( / ))"

def command(dir, name)
  Open3.capture2e("ruby", "-W0", "-I#{CHECKOUT}/lib", "#{CHECKOUT}/exe/sigfactory", name, chdir: dir).first
end

def written(dir)
  said = command(dir, "rbs")
  return "no results: #{said.lines.last(3).join[0, 200]}" unless File.exist?("#{dir}/.sigfactory/results.json")

  rows = JSON.parse(File.read("#{dir}/.sigfactory/results.json"))["parameters"].select { _1["owner"] == "::Zprobe" && _1["method"] == "note" }
  rows.map { _1["type"] || "untyped (#{_1["reason"].to_s[0, 110]})" }.join(" ; ")
end

Array.new(3) do
  Thread.new do
    while (name, files, expression = WORK.pop)
      Dir.mktmpdir do |dir|
        FileUtils.cp_r("#{APP}/.", dir)
        File.write("#{dir}/config/sigfactory.rb", "\nSigfactory.infer_types = true\n", mode: "a")
        files.each { |path, text| FileUtils.mkdir_p(File.dirname("#{dir}/#{path}")) && File.write("#{dir}/#{path}", text) }
        real, = Open3.capture2e(PLAIN, "bin/rails", "runner", "$zseen = []; #{format(SHOWN, expression)}", chdir: dir)
        type = written(dir)
        lines = command(dir, "check").lines.grep(/#{files.keys.map { Regexp.escape(_1) }.join("|")}/)
        said = real[/^REAL (.*)/, 1] || "error #{real.lines.grep(/Error|undefined|raise/).first.to_s.strip[0, 120]}"
        puts "#{name.ljust(30)} | real #{said} | #{type}#{lines.map { "\n      #{_1.strip[0, 230]}" }.join}"
      end
    end
  end
end.each(&:join)
