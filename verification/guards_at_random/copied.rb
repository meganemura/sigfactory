# frozen_string_literal: true

# As run.rb, for `check`: the tested variable is copied into another (`@low = @top`), code at random stands before and after, and the last
# line calls `succ` on the copy. Where Ruby met nil there, `check` must report the line. That asks the notes that stand on other notes.
#
#   SEED=1 COUNT=300 BUNDLE_GEMFILE=<checkout>/Gemfile bundle exec ruby copied.rb CHECKOUT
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
  "class #{name}\n  def wipe = 1\n  def wipe=(_one)\n    @top = nil\n  end\n  def initialize\n    @top = nil\n    @low = nil\n  end\n  def fill = @top = 1\n  def filled = fill\n  def same(one) = one\n  def clear_low = @low = nil\n  def fill_low = @low = 1\n  def wipe_low = 1\n  def wipe_low=(_one)\n    @low = nil\n  end\n  def coin = $coins.shift == 1\n  def some = $coins.shift == 1 ? [1, 2] : []\n  def pair = [$coins.shift]\n  def one_of = $coins.shift == 1 ? [] : nil\n" \
    "  def clear = @top = nil\n  def keep\n    yield\n    1\n  end\n  def stop = raise(\"stop\")\n  def go\n    #{body.gsub("\n", "\n    ")}\n    @low.succ\n  end\nend\n"
end
rows = []
at = 0
while rows.size < COUNT
  at += 1
  name = "Deal#{SEED}x#{at}"
  copy = pick(["@low = @top", "@low = @top", "@low = same(@top)", "@low = (@top)", "@low = @top || nil", "@low = @top&.succ", "@low = [@top].first", "coin ? (@low = @top) : (@low = 2)", "@low = @top if coin", "@low ||= @top", "y = @top\n@low = y", "@low = coin ? @top : 1", "tap { @low = @top }", "@low, y = @top, 1", "y = -> { @low = @top }\n@top = nil if coin\ny.call"])
  low = part(DICE.rand(2)).gsub("@top", "@low").gsub("clear", "clear_low").gsub("wipe", "wipe_low").gsub("fill", "fill_low")
  body = [DICE.rand(3).zero? ? part(1 + DICE.rand(2)) : pick(GUARDS), *(part(1) if DICE.rand(3).zero?), copy, *(low if DICE.rand(2).zero?)].join("\n")
  next unless body.include?("@top") && GUARDS.any? { body.include?(_1) }

  # Names of its own, so that one class says nothing of the next.
  text = source(name, body).gsub(/@(top|low)\b/) { "@#{$1}_#{at}" }
  begin
    $VERBOSE = nil
    Object.class_eval(text, name, 1)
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
    rescue NoMethodError => e
      e.name == :succ && e.receiver.nil? && e.backtrace_locations&.first&.lineno == text.lines.index { _1.match?(/^    @low_\d+\.succ$/) } + 1 ? nil : :raised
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
  Open3.capture2e(env, "ruby", "-W0", "-I#{CHECKOUT}/lib", "#{CHECKOUT}/exe/sigfactory", "rbs", chdir: dir)
  said = Open3.capture2e(env, "ruby", "-W0", "-I#{CHECKOUT}/lib", "#{CHECKOUT}/exe/sigfactory", "check", "--no-baseline", chdir: dir).first
  vars = JSON.parse(File.read(File.join(dir, ".sigfactory/results.json"))).fetch("variables").to_h { [_1["name"], _1["type"]] }
  count = Hash.new(0)
  rows.each do |name, text, gave|
    line = text.lines.index { _1.match?(/^    @low_\d+\.succ$/) } + 1
    told = said.include?("lib/#{name.downcase}.rb:#{line}:")
    type = vars[text[/@low_\d+/]]
    kind = if type.nil? then :untyped
    elsif told then gave.key?(NilClass) ? :told_right : :told_never_seen
    elsif gave.key?(NilClass) then :WRONG
    else :quiet_right
    end
    count[kind] += 1
    puts "WRONG #{name}: gave #{gave}, #{type}\n#{text[/  def go\n.*/m]}" if kind == :WRONG
  end
  puts "seed #{SEED}: #{count.sort_by { _1.to_s }.map { |kind, times| "#{kind} #{times}" }.join(", ")}"
end
