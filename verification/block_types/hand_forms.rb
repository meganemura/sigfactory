# frozen_string_literal: true
# What a def hands its block, against the block type that sigfactory writes. SIGFACTORY=<checkout> ruby hand_forms.rb [PATTERN]
# prints the signature of Box#each_it with SIGFACTORY_BLOCK_TYPES=1 and the classes that |*all| (or |a, b|) got from Ruby.
require "tmpdir"; require "fileutils"
F = {}
add = ->(name, body, more: "", make: "Box.new", call: "each_it", pair: false) { F[name] = ["class Box\n#{body.gsub(/^(?=.)/, "  ")}\nend\n#{more}", "#{make}.#{call}", pair] }
add.("control one", "def each_it = yield(1)")
add.("control two", "def each_it\n  yield 1, :a\n  yield 2, :b\nend")
add.("control nothing", "def each_it = yield")
add.("control own", "def each_it = yield(Low.new)", more: "class Low\nend\n", pair: true)
add.("lone struct", "def each_it = yield(Low.new(1))", more: "Low = Struct.new(:to_ary)\n".sub("1", "[1]"), pair: true)
F["lone struct"][0] = F["lone struct"][0].sub("Low.new(1)", "Low.new([1, :b])")
add.("lone attr", "def each_it = yield(Low.new)", more: "class Low\n  attr_reader :to_ary\n  def initialize = @to_ary = [1, :b]\nend\n", pair: true)
add.("lone alias", "def each_it = yield(Low.new)", more: "class Low\n  def parts = [1, :b]\n  alias to_ary parts\nend\n", pair: true)
add.("lone define", "def each_it = yield(Low.new)", more: "class Low\n  %w[ary].each { |n| define_method(\"to_\#{n}\") { [1, :b] } }\nend\n", pair: true)
add.("lone singleton", "def each_it\n  low = Low.new\n  def low.to_ary = [1, :b]\n  yield low\nend", more: "class Low\nend\n", pair: true)
add.("lone class", "def each_it = yield(Low)", more: "class Low\n  def self.to_ary = [1, :b]\nend\n", pair: true)
add.("lone module", "def each_it = yield(Low.new)", more: "module Parts\n  def to_ary = [1, :b]\nend\nclass Low\nend\nLow.include(Parts)\n", pair: true)
add.("lone delegator", "def each_it = yield(Low.new([1, :b]))", more: "class Low\n  extend Forwardable\n  def_delegators :@all, :to_ary\n  def initialize(all) = @all = all\nend\n", pair: true)
F["lone delegator"][0] = "require \"forwardable\"\n" + F["lone delegator"][0]
add.("lone below", "def initialize(low = Low.new) = @low = low\ndef each_it = yield(@low)", more: "class Low\nend\nclass Pair < Low\n  def to_ary = [1, :b]\nend\nMADE = Box.new(Pair.new)\n", make: "MADE", pair: true)
add.("lone string below", "def each_it = yield(Text.new(\"a\"))", more: "class Text < String\n  def to_ary = [1, :b]\nend\n", pair: true)
add.("self elsewhere", "def each_it = Low.new.on_it { yield self, 1 }", more: "class Low\n  def on_it(&) = instance_exec(&)\nend\n")
add.("self by exec", "def each_it = Low.new.instance_exec { yield self, 1 }", more: "class Low\nend\n")
add.("self in class new", "def each_it\n  Class.new { yield self, 1 }\nend")
add.("a pure reader", "attr_reader :name\ndef initialize = @name = \"a\"\ndef clear = @name = nil\ndef each_it\n  return unless name\n  clear\n  yield name, 1\nend")
add.("a variable", "def initialize = @name = \"a\"\ndef clear = @name = nil\ndef each_it\n  return unless @name\n  clear\n  yield @name, 1\nend")
add.("a doubted local", "def each_it\n  n = 1\n  2.times { n = :s }\n  yield n, 1\nend")
add.("a second local", "def each_it\n  n = 1\n  2.times { n = :s }\n  m = n\n  yield m, 1\nend")
add.("after a yield", "def each_it\n  n = 1\n  yield n, 1\n  n = :s\n  yield n, 1\nend")
add.("a loop", "def each_it\n  n = nil\n  2.times do\n    yield n, 1\n    n = :s\n  end\nend")
add.("a rescue", "def each_it\n  n = 1\n  begin\n    n = :s\n    raise \"x\"\n  rescue StandardError\n    yield n, 1\n  end\nend")
add.("next in a block", "def each_it\n  v = [1].map { |x| next :s if x == 1\n    2 }\n  yield v.first, 1\nend")
add.("ruby's own replaced", "def each_it = yield(\"a\".size, 1)", more: "class String\n  def size = :s\nend\n")
add.("a list changed", "def each_it\n  all = [1]\n  yield all, 1\n  yield all.first, 1\nend", make: "Box.new.tap { |b| b.each_it { |a, _| a[0] = :s if a.is_a?(Array) } }")
add.("a string of a list", "def each_it\n  all = [1]\n  other(all)\n  yield all.first, 1\nend\ndef other(all) = all[0] = :s")
add.("alias", "def each_it = yield(1)\nalias each_two each_it", call: "each_two")
add.("a default block value", "def each_it(n = yield(:s, 1)) = yield(1, 1)")
add.("own proc", "def proc = :kept\ndef each_it = yield(proc, 1)")
add.("block by proc new", "def each_it\n  yield 1\n  other(&Proc.new { |x| yield x })\nend\ndef other = yield(:s)")
add.("a block in a block", "def each_it = other { |x| yield x, 1 }\ndef other = yield(:s)")
add.("extended", "def each_it = yield(1)", more: "module Loud\n  def each_it = yield(:s)\nend\n", make: "Box.new.extend(Loud)")
add.("prepended late", "def each_it = yield(1)", more: "module Loud\n  def each_it = yield(:s)\nend\nBox.prepend(Loud)\n")
add.("a singleton", "def each_it = yield(1)", more: "BOX = Box.new\ndef BOX.each_it = yield(:s)\n", make: "BOX")
add.("a class below", "def each_it = yield(1)", more: "class Low < Box\n  def each_it = yield(:s)\nend\n", make: "Low.new")
add.("a class made", "def each_it = yield(1)", more: "LOW = Class.new(Box) { def each_it = yield(:s) }\n", make: "LOW.new")
add.("instance exec of self", "def each_it = yield(self, 1)", more: "class Low < Box\nend\n", make: "Low.new")
add.("untyped beside", "def each_it(a = nil, b = :s) = yield(a, b.to_s)")
if $PROGRAM_NAME == __FILE__
  F.each do |name, (text, call, pair)|
    next unless name.match?(ARGV[0] || "")
    Dir.mktmpdir do |d|
      FileUtils.mkdir_p(["#{d}/lib", "#{d}/config"]); File.write("#{d}/lib/probe.rb", text)
      File.write("#{d}/probe.gemspec", "Gem::Specification.new { |s| s.name = \"probe\"; s.version = \"0\"; s.summary = \"x\"; s.authors = [\"x\"] }\n")
      File.write("#{d}/config/sigfactory.rb", "Sigfactory.infer_types = true\n")
      File.write("#{d}/Steepfile", "target :lib do\n  check \"lib\"\n  signature \"sig\"\nend\n")
      got = IO.popen(["ruby", "-e", "load ARGV[0]; seen = []; #{call} { |#{pair ? "a, b" : "*a"}| seen << #{pair ? "a.class" : "a.map(&:class)"} }; print seen.uniq.inspect", "#{d}/lib/probe.rb"], err: %i[child out], &:read)
      root = ENV.fetch("SIGFACTORY")
      out = IO.popen([{ "SIGFACTORY_BLOCK_TYPES" => "1" }, "bundle", "exec", "ruby", "-I#{root}/lib", "#{root}/exe/sigfactory", "rbs", chdir: d, err: %i[child out]], &:read)
      sig = Dir["#{d}/sig/**/*.rbs"].flat_map { |f| File.readlines(f) }.grep(/def each_it/).map(&:strip)
      puts "#{name.ljust(24)} #{sig.empty? ? out[0, 200] : sig.join(" ; ")}   GOT #{got[0, 90]}"
    end
  end
end
