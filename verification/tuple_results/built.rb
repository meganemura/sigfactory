# frozen_string_literal: true

# The callers of callers.rb through sigfactory itself: each one is a plain
# project of its own, checked with the tuple rule off and on, so a tuple
# that some use takes back is taken back here too.
#
#   BUNDLE_GEMFILE=<checkout>/Gemfile SIGFACTORY=<checkout> \
#     bundle exec ruby built.rb [NAMES]
#
# NEW is a line that only the rule brings, both one that stands without it too.
require "open3"
require "tmpdir"

source = File.read(File.join(__dir__, "callers.rb"))
eval(source[/^RESULTS = .*?^\}\.freeze/m].sub("RESULTS", "::RESULTS"))
eval(source[/^CALLERS = .*?^\}\.freeze/m].sub("CALLERS", "::CALLERS"))
eval(source[/^SUPPORT = .*?^RUBY$/m].sub("SUPPORT", "::SUPPORT"))
checkout = ENV.fetch("SIGFACTORY")
names = ARGV.map(&:to_sym)
right = CALLERS.reject { |name, _| name.end_with?("_wrong") }
cases = names.empty? ? right : right.slice(*names)

# The lines of the check for one caller.
said = lambda do |body, on|
  Dir.mktmpdir do |dir|
    %w[lib config].each { Dir.mkdir("#{dir}/#{_1}") }
    File.write("#{dir}/one.gemspec", "Gem::Specification.new { |s| s.name = \"one\" }\n")
    used = RESULTS.select { |name, _| body.match?(/\b#{name}\b/) || SUPPORT.lines.any? { |line| body.include?(line[/def (\w+)/, 1].to_s) && line.include?(name.to_s) } }
    support = SUPPORT.lines.select { |line| (name = line[/def (\w+)/, 1] || line[/accessor :(\w+)/, 1]) && body.include?(name) }.join
    File.write("#{dir}/lib/one.rb", "class Row < Struct.new(:total)\nend\n\nclass Callers\n#{used.map { |name, (text, *)| "def #{name}(flag = true) = #{text}\n" }.join}#{support}  def run_it\n#{body}\n  end\nend\n")
    env = { "SIGFACTORY_TUPLE_RESULTS" => on, "SIGFACTORY_CHECKER" => ENV.fetch("SIGFACTORY_CHECKER", "scarp") }
    run = ->(*words) { Open3.capture2e(env, "ruby", "-I#{checkout}/lib", "#{checkout}/exe/sigfactory", *words, chdir: dir).first }
    run.call("init")
    File.write("#{dir}/config/sigfactory.rb", "Sigfactory.infer_types = true\n")
    run.call("rbs")
    log = run.call("check", "--no-baseline")
    lines = log.lines.filter_map { [$1, $2] if _1 =~ /\Alib\/one\.rb:(\d+:\d+): \[\w+\] (.*)/ }
    abort "#{body}\n#{log}" unless lines.any? || log.match?(/no diagnostics|0 diagnostics/i)
    [lines, File.read("#{dir}/sig/sigfactory/lib/one.rbs").include?("-> [")]
  rescue Errno::ENOENT
    [lines, Dir["#{dir}/sig/sigfactory/**/*.rbs"].any? { |path| File.read(path).match?(/-> \(?\[/) }]
  end
end

queue = Queue.new
cases.each { queue << _1 }
rows = {}
Array.new(3) do
  Thread.new do
    while (name, body = begin queue.pop(true) rescue nil end)
      on, tuple = said.call(body, "1")
      off, = on.empty? ? [[]] : said.call(body, "0")
      fresh = on.reject { |at, _| off.any? { |other, _| other == at } }
      word = if fresh.any? then "NEW" elsif on.any? then "both" else "quiet" end
      rows[name] = "#{word.ljust(5)} #{name.to_s.ljust(24)} #{tuple ? "tuple" : "list "} #{(fresh.any? ? fresh : on).first&.last.to_s[0, 150]}"
    end
  end
end.each(&:join)
cases.each_key { puts rows.fetch(_1) }
puts rows.values.map { _1[/\A\w+/] }.tally.map { |word, count| "#{word} #{count}" }.join(", ")
