# frozen_string_literal: true

# Random defs that find a record and go on, each asked of the rule alone and then run by Ruby with a key that is a list. Where the rule says
# "one record", the list must not leave the def: not as its result, not to a method, and not into a variable or a block.
#
#   SEED=1 COUNT=4000 BUNDLE_GEMFILE=<checkout>/Gemfile bundle exec ruby random_defs.rb CHECKOUT
$LOAD_PATH.unshift("#{ARGV.fetch(0)}/lib")
require "sigfactory"
require "sigfactory/cli"
R = Random.new(ENV.fetch("SEED", "1").to_i)
$leaks = []
Record = Struct.new(:name) { def self.find(key) = key.is_a?(Array) ? [new("a"), new("b")] : new("a") }
class Other
  def poke(one = nil) = (one.sure = nil if one)
  def give(*all, **more) = ($leaks.concat([*all, *more.values].grep(Array).select { _1.first.is_a?(Record) }); all.first)
  def run = yield(1)
end
class Base
  attr_accessor :sure, :more
  def initialize(sure, more) = (@sure, @more = sure, more)
  def yes = true
  def no = nil
  def wipe = @sure = nil
  def keep(*all, **more) = Other.new.give(*all, **more)
  def go(*all) = keep(*all)
  def params = { a: 1 }
  def each_one = yield(1)
end
pick = ->(*all) { all[R.rand(all.size)] }
expr = nil
cond = lambda do |deep|
  pick.("@sure", "@sure", "@more", "found", "found", "!found", "yes", "no", "key", "!@sure", "found.nil?", "found.name", "found&.name", "found.name == 1", "key.is_a?(Array)", "true", "false", "params[:a]", "found.is_a?(Record)",
        *(deep.positive? ? ["(#{cond.(deep - 1)})", "#{cond.(deep - 1)} && #{cond.(deep - 1)}", "#{cond.(deep - 1)} || #{cond.(deep - 1)}", "!(#{cond.(deep - 1)})", "(#{cond.(deep - 1)} and #{cond.(deep - 1)})", "@sure&.then { #{expr.(0)} }"] : []))
end
expr = lambda do |deep|
  pick.("found", "found.name", "found&.name", "1", "nil", "key", "keep(1)", "wipe", "Other.new.poke(self)", "Other.new.poke", "keep(found.name, found)", "keep(found, found.name)", "[found.name, 1]", "{ a: found.name }", "\"\#{found.name}\"",
        "found.name.size", "Other.new.give(found.name)", "Other.new.give(a: found)", "[1].each { wipe }", "[1].each { found.name }", "[].each { found.name }", "Other.new.run { found.name }", "each_one { |one| one }", "self.sure = nil", "@sure = nil", "(@sure = 1)",
        "found.name = 1", "[1].push(found.name)", "params", "super(1)", "yield", "wiper.call", "wiper.()", "wiper&.call", "@more&.to_s(found.name)", "@more&.push(found.name)", "found.then { 1 }", "found.size", "(return found.name)", "(return 1)", "@sure ||= 1", "@sure &&= nil", "self.sure &&= nil",
        *(deep.positive? ? ["(#{cond.(1)} ? #{expr.(deep - 1)} : #{expr.(deep - 1)})", "#{cond.(1)} && (#{expr.(deep - 1)})", "#{cond.(1)} || (#{expr.(deep - 1)})", "(#{expr.(deep - 1)}; #{expr.(deep - 1)})", "Other.new.give(#{expr.(deep - 1)}, #{expr.(deep - 1)})"] : []))
end
line = lambda do |deep|
  pick.("found.name if @sure", "found.name if @sure", expr.(1), expr.(1), "other = #{expr.(1)}", "@kept = #{expr.(0)}", "return #{expr.(0)} if #{cond.(1)}", "return #{expr.(0)} unless #{cond.(1)}", "#{expr.(1)} if #{cond.(1)}", "#{expr.(1)} unless #{cond.(1)}", "#{cond.(1)} or return #{expr.(0)}",
        "#{cond.(1)} and return #{expr.(0)}", "#{expr.(0)} while @never", "one, two = #{expr.(0)}, #{expr.(0)}", "@sure, two = nil, 1", "self.sure, two = nil, 1", "found.name += 1", "case found.name\nwhen 1 then #{expr.(0)}\nend", "case 1\nwhen 2 then found.name\nend", "for one in [] do found.name end", "defined?(found.name)",
        *(deep.positive? ? ["if #{cond.(1)}\n#{line.(deep - 1)}\n#{line.(deep - 1)}\nend", "if #{cond.(1)}\n#{line.(deep - 1)}\nelse\n#{line.(deep - 1)}\nend", "if #{cond.(1)}\n#{line.(deep - 1)}\nelsif #{cond.(1)}\n#{line.(deep - 1)}\nend", "unless #{cond.(1)}\n#{line.(deep - 1)}\nelse\n#{line.(deep - 1)}\nend"] : []))
end
count, held, wrong = 0, 0, Hash.new { |hash, key| hash[key] = [] }
ENV.fetch("COUNT", "4000").to_i.times do
  test = pick.("", " if @sure", " if @sure", " if @sure && yes", " if yes && @sure", " if @more && @sure", " if @sure&.itself", " if (@sure)")
  head = pick.("found = Record.find(key)#{test}", "found = Record.find(key)#{test}", "found ||= Record.find(key)#{test}")
  before = pick.("", "", "wiper = -> { @sure = nil }\n", "found = nil\n", "later = -> { found }\n")
  before += "wiper = nil\n" unless before.include?("wiper")
  text = "def go(key, given = nil)\n#{before}#{head}\n#{Array.new(1 + R.rand(3)) { line.(1) }.join("\n")}\n#{pick.("found", "found", "1", "found.name")}\nend"
  $VERBOSE = nil
  result = Prism.parse(text)
  next if result.failure?

  count += 1
  found = Sigfactory::OneRecord.of(text)
  next if found.empty? || found.any? { |one| one.names.any? { Array.method_defined?(_1) } }

  held += 1
  kind = Class.new(Base)
  kind.class_eval(text)
  [[1, 1], [1, nil], [nil, 1], [nil, nil]].each do |sure, more|
    $leaks.clear
    one = kind.new(sure, more)
    value = begin
      one.go([1, 2]) { 1 }
    rescue NoMethodError, ArgumentError, TypeError
      nil
    end
    $leaks << value if value.is_a?(Array) && value.first.is_a?(Record)
    next if $leaks.empty?

    cause = text.scan(/poke\(self\)|wiper(?:&?\.call|\.\(\))|self\.sure &&= nil|self\.sure, two|yield|super\(1\)/).uniq.sort.join(" + ")
    wrong[cause] << text
    break
  end
end
puts "#{count} defs, #{held} read as one record, #{wrong.values.sum(&:size)} let the list out"
wrong.sort_by { |_, all| -all.size }.each { |cause, all| puts "#{all.size} with #{cause.empty? ? "none of the known causes" : cause}"; puts all.min_by(&:size).gsub(/^/, "    ") if ENV["SHOW"] || cause.empty? }
