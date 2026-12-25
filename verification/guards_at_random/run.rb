# frozen_string_literal: true

# Methods put together at random around a test of an instance variable, all in one plain project: `return 0 unless @top` stands in a
# loop, behind `||=`, in what a safe call is given, beside an ensure that clears the variable, and so on, up to three deep. Ruby runs
# each method for both values and for many turns of its coins, and one whose result was nil must not have a type without nil.
#
#   SEED=1 COUNT=300 BUNDLE_GEMFILE=<checkout>/Gemfile bundle exec ruby run.rb CHECKOUT
require "fileutils"
require "tmpdir"
require "timeout"
require "json"
require "open3"
CHECKOUT = ARGV.fetch(0)
SEED = ENV.fetch("SEED", "1").to_i
COUNT = ENV.fetch("COUNT", "300").to_i
DICE = Random.new(SEED)
def pick(list) = list[DICE.rand(list.size)]

GUARDS = ["return 0 unless @top", "return 0 unless @top", "return 0 unless @top", "return 0 if @top.nil?", "@top or return 0", "@top || (return 0)", "raise \"x\" unless @top", "return 0 if !@top || coin", "return 0 unless @top && coin",
          "return 0 unless coin && @top", "return 0 unless @top or coin", "unless @top\nreturn 0\nend", "if @top\n1\nelse\nreturn 0\nend", "@top ||= 1", "@top = 1", "fill unless @top", "@top.then { |one| return 0 unless one }", "next 0 unless @top", "break unless @top",
          "case @top\nwhen nil then return 0\nend", "stop unless @top", "return 0 unless (kept = @top)", "return 0 if @top == nil", "(return 0) if @top.nil?"].freeze
CLEARS = ["@top = nil", "clear", "clear if coin", "self.wipe = nil", "@top, y = nil, 1", "(y, @top), z = [1, nil], 2", "@top &&= nil", "self.wipe &&= nil", "@top = (coin ? 1 : nil)", "for @top in [nil] do 1 end",
          "tap { clear }", "begin\nraise \"a\"\nrescue => self.wipe\n1\nend", "case [nil]\nin [y] then @top = y\nend", "keep { clear }", "@top = nil if y"].freeze
PLAIN = ["y = 1", "y = @top", "coin", "1", "y = nil", "return @top", "return @top if coin", "raise \"b\" if coin", "next if coin", "break if coin"].freeze
AROUND = [
  ->(a, b) { "x = pair.first\nx ||= (#{a})" }, ->(a, _) { "x = nil\nx &&= (#{a})" }, ->(a, _) { "@one ||= (#{a})" }, ->(a, _) { "x = one_of\nx&.push((#{a}))" }, ->(a, _) { "coin && (#{a})" }, ->(a, _) { "coin || (#{a})" }, ->(a, _) { "(#{a}) if coin" },
  ->(a, b) { "if coin\n#{a}\nelse\n#{b}\nend" }, ->(a, b) { "if (#{a}\ncoin)\n#{b}\nend" }, ->(a, b) { "begin\n#{a}\nensure\n#{b}\nend" }, ->(a, b) { "begin\n#{a}\nrescue\n#{b}\nend" }, ->(a, b) { "begin\n#{a}\nrescue ArgumentError\n1\nelse\n#{b}\nend" },
  ->(a, b) { "n = 0\nbegin\nn += 1\n#{a}\nraise \"r\" if coin\nrescue\nretry if n < 3\n#{b}\nend" }, ->(a, _) { "(begin\n#{a}\nend) rescue 0" }, ->(a, b) { "while coin\n#{a}\n#{b}\nend" }, ->(a, b) { "until !coin\n#{a}\n#{b}\nend" }, ->(a, b) { "begin\n#{a}\n#{b}\nend while coin" },
  ->(a, b) { "while (#{a}\ncoin)\n#{b}\nend" }, ->(a, b) { "for i in some do\n#{a}\n#{b}\nend" }, ->(a, b) { "for i in (#{a}\nsome) do\n#{b}\nend" }, ->(a, b) { "case coin\nwhen true then (#{a})\nelse (#{b})\nend" }, ->(a, b) { "case 1\nwhen (#{a}\n2), 1 then (#{b})\nend" },
  ->(a, b) { "case 1\nwhen 1, (#{a}\n2) then (#{b})\nend" }, ->(a, b) { "case 1\nwhen 2 then 1\nwhen (#{a}\n1) then (#{b})\nend" }, ->(a, b) { "case [1, 2]\nin [q, r] if (#{a}\ncoin) then (#{b})\nin [q, r] then 1\nend" }, ->(a, b) { "some.each { #{a}\n#{b} }" }, ->(a, b) { "[1].each { #{a} }\n#{b}" },
  ->(a, _) { "tap { #{a} }" }, ->(a, _) { "keep { #{a} }" }, ->(a, b) { "y = -> { #{a} }\n#{b}\ny.call if coin" }, ->(a, b) { "[(#{a}), (#{b})]" }, ->(a, _) { "\"a\#{(#{a})}b\"" }, ->(a, b) { "loop do\n#{a}\n#{b}\nbreak\nend" }, ->(a, b) { "catch(:x) do\n#{a}\nthrow :x if coin\n#{b}\nend" },
  ->(a, b) { "y = if coin then (#{a}) else (#{b}) end" }, ->(a, b) { "(#{a}) ? (#{b}) : 1" }, ->(a, _) { "defined?((#{a}))" }, ->(a, _) { "list = [1]\nlist[0] ||= (#{a})" }, ->(a, b) { "!(#{a})\n#{b}" }, ->(a, b) { "#{a}\n#{b}" }, ->(a, b) { "#{b}\n#{a}" }, ->(a, b) { "#{a}\n#{b}" },
  ->(a, b) { "unless coin\n#{a}\nend\n#{b}" }, ->(a, b) { "y, z = (#{a}), (#{b})" }, ->(a, b) { "BEGIN_AT = nil if false\n#{a}\n#{b}".sub(/\A.*\n/, "") }, ->(a, _) { "1 if false..(#{a})" }, ->(a, _) { "@one = (#{a}\n1)" }, ->(a, b) { "(#{a}\ncoin) and (#{b})" }, ->(a, b) { "(#{a}\ncoin) or (#{b})" }
].freeze
def part(deep) = deep.zero? || DICE.rand(4).zero? ? pick([GUARDS, GUARDS, GUARDS, CLEARS, PLAIN]).then { pick(_1) } : pick(AROUND).call(part(deep - 1), part(deep - 1))
def clear?(text) = CLEARS.any? { text.include?(_1) }

$coins = []
def source(name, body)
  "class #{name}\n  def wipe = 1\n  def wipe=(_one)\n    @top = nil\n  end\n  def initialize = @top = nil\n  def fill = @top = 1\n  def filled = fill\n  def coin = $coins.shift == 1\n  def some = $coins.shift == 1 ? [1, 2] : []\n  def pair = [$coins.shift]\n  def one_of = $coins.shift == 1 ? [] : nil\n" \
    "  def clear = @top = nil\n  def keep\n    yield\n    1\n  end\n  def stop = raise(\"stop\")\n  def go\n    #{body.gsub("\n", "\n    ")}\n    @top\n  end\nend\n"
end
rows = []
at = 0
while rows.size < COUNT
  at += 1
  name = "Deal#{SEED}x#{at}"
  body = [part(1 + DICE.rand(3)), *(part(DICE.rand(2)) if DICE.rand(2).zero?)].join("\n")
  next unless body.include?("@top") && GUARDS.any? { body.include?(_1) }

  # Names of its own, so that one class says nothing of the next.
  text = source(name, body).gsub(/@top\b/) { "@top_#{at}" }
  begin
    $VERBOSE = nil
    Object.class_eval(text)
  rescue SyntaxError
    next
  end
  klass = Object.const_get(name)
  gave = Hash.new(0)
  64.times do |turn|
    one = klass.new
    one.fill if turn.odd?
    $coins = Array.new(12) { |bit| turn < 2 ? 0 : DICE.rand(2) }
    value = begin
      Timeout.timeout(0.05) { one.go }
    rescue Timeout::Error
      gave.clear
      break
    rescue StandardError, UncaughtThrowError, LocalJumpError
      :raised
    end
    gave[value.class] += 1 unless value == :raised
  end
  rows << [name, text, gave] if gave.any?
end
Dir.mktmpdir do |dir|
  FileUtils.mkdir_p([File.join(dir, "lib"), File.join(dir, "config")])
  File.write(File.join(dir, "probe.gemspec"), %(Gem::Specification.new { |s| s.name = "probe" }\n))
  File.write(File.join(dir, "Steepfile"), "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n")
  File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
  rows.each { |name, text, _| File.write(File.join(dir, "lib/#{name.downcase}.rb"), text) }
  # Something that calls each one, so that no name goes without a caller.
  File.write(File.join(dir, "lib/play.rb"), "class Play\n  def all\n#{rows.map { "    #{_1.first}.new.filled\n    #{_1.first}.new.go\n" }.join}    1\n  end\nend\n")
  env = { "SIGFACTORY_CHECKER" => "scarp" }
  out, status = Open3.capture2e(env, "ruby", "-W0", "-I#{CHECKOUT}/lib", "#{CHECKOUT}/exe/sigfactory", "rbs", chdir: dir)
  abort out.lines.last(5).join unless status.success?
  decided = JSON.parse(File.read(File.join(dir, ".sigfactory/results.json"))).fetch("methods").select { _1["name"] == "go" }.to_h { [_1["owner"].delete_prefix("::"), _1["type"]] }
  count = Hash.new(0)
  rows.each do |name, text, gave|
    type = decided[name]
    kind = if type.nil? then :untyped
    elsif gave.key?(NilClass) && !type.match?(/\bnil\b|\?/) then :WRONG
    elsif type.match?(/\bnil\b|\?/) then gave.key?(NilClass) ? :nil_right : :nil_never_seen
    else :no_nil_right
    end
    count[kind] += 1
    puts "WRONG #{name}: #{type}, gave #{gave}\n#{text[/  def go\n.*/m]}" if kind == :WRONG
  end
  JSON.parse(File.read(File.join(dir, ".sigfactory/results.json"))).fetch("methods").select { _1["name"] == "go" && _1["type"].nil? }.map { _1["reason"].to_s.gsub(/Deal\w+|\d+/, "N") }.tally.sort_by { -_2 }.first(8).each { |why, times| puts "  #{times} #{why[0, 260]}" } if ENV["WHY"]
  puts JSON.parse(File.read(File.join(dir, ".sigfactory/results.json"))).fetch("variables").select { _1["name"].start_with?("@top") && _1["type"].nil? }.map { _1["reason"].to_s.gsub(/\d+/, "N") }.tally.map { |why, times| "  @top #{times} #{why[0, 260]}" } if ENV["WHY"]
  puts "seed #{SEED}: #{count.sort_by { _1.to_s }.map { |kind, times| "#{kind} #{times}" }.join(", ")}"
end
