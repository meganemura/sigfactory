# frozen_string_literal: true

# Right code that keeps its own object in a local and reads it in a block
# that runs on another one, in many forms of the write, the block, and what
# the def does with the local after. Ruby runs each def, and each line that
# `sigfactory check` reports in a def that ran is a false finding. Each
# block stands once more with a mistake in it, which has to stay reported.
#
#   SIGFACTORY=<checkout> ruby noted_code.rb FOLDER    # SIGNED=0: the defs give `untyped`, SIGNED=no: no signature has them
require "fileutils"
require "json"
require "open3"

BLOCKS = {
  "one line" => "Other.new.instance_eval { me.zed }", "lines" => "Other.new.instance_eval do\n  me.zed\nend", "lines, a parameter" => "Other.new.instance_exec(1) do |n|\n  me.add(n)\nend",
  "braces" => "Other.new.instance_eval {\n  me.zed\n}", "class_eval" => "Other.class_eval do\n  me.zed\nend", "define_method" => "Other.define_method(:kept) do\n  me.zed\nend\nOther.new.kept",
  "Class.new" => "Class.new do\n  me.zed\nend", "Class.new, a def in it" => "Class.new do\n  define_method(:a) do\n    me.zed\n  end\nend.new.a", "Struct.new" => "Struct.new(:a) do\n  me.zed\nend",
  "each in it" => "Other.new.instance_eval do\n  [1].each do |n|\n    me.add(n)\n  end\nend", "it in each" => "[1].each do |n|\n  Other.new.instance_eval do\n    me.add(n)\n  end\nend",
  "a comment there" => "Other.new.instance_eval do # calls back\n  me.zed\nend", "handed on" => "Other.new.instance_eval do\n  Holder.new(me).held.zed\nend", "in a list" => "Other.new.instance_eval do\n  [me].first.zed\nend",
  "two blocks" => "Other.new.instance_eval do\n  me.zed\nend\nOther.new.instance_eval do\n  me.add(1)\nend", "a singleton def" => "thing = Other.new\nthing.define_singleton_method(:way) do\n  me.zed\nend\nthing.way",
  "a heredoc" => "<<~TEXT\n  \#{Other.new.instance_eval { me.zed }}\nTEXT", "a lambda in it" => "Other.new.instance_eval do\n  -> { me.zed }.call\nend", "a guard" => "Other.new.instance_eval do\n  me.zed if me\nend",
  "a comparison" => "Other.new.instance_eval do\n  me == self\nend", "case" => "Other.new.instance_eval do\n  case me\n  when Q then me.zed\n  end\nend", "is_a?" => "Other.new.instance_eval do\n  me.is_a?(Low) ? me.low : me.zed\nend"
}.freeze
# What the def does with the local after the block, with the result its own
# signature gives it.
AFTER = {
  "nothing" => ["nil", "nil"], "a call" => ["me.zed", "Integer"], "me" => ["me", "self"], "me, by tap" => ["me.tap { 1 }", "self"], "me, kept from a call" => ["done = me.itself\ndone", "self"],
  "me, from a call that gives self" => ["me.chain", "self"], "a call kept" => ["done = me.chain\ndone.zed", "Integer"], "me, kept from chain" => ["done = me.chain\n1.then { done }", "self"], "return" => ["return me if me.zed\nme", "self"],
  "self" => ["self", "self"], "a list" => ["[me]", "Array[self]"], "a list of calls" => ["[me.chain]", "Array[self]"], "or nil" => ["me.zed ? me.chain : nil", "self?"], "handed to a method that takes self" => ["same(me)", "bool"], "handed, a call" => ["same(me.chain)", "bool"],
  "narrowed" => ["me.is_a?(Low) ? me.low : me.zed", "Integer"], "narrowed, kept" => ["done = me.itself\ndone.is_a?(Low) ? done.low : 2", "Integer"], "a write" => ["me.size = 2\nme.size", "Integer"], "add to it" => ["me.size += 2\nme.size", "Integer"], "safe" => ["me&.zed", "Integer?"], "to_proc" => ["[1].map { me.add(_1) }", "Array[Integer]"],
  "yield" => ["give { me }", "self"], "yield, a call" => ["give { me.chain }", "self"], "ivar" => ["@held = me\n@held", "self?"], "ivar, a call" => ["@held = me.chain\n@held", "self?"]
}.freeze
CLASS = <<~RUBY
  class Holder
    def initialize(held) = @held = held
    attr_reader :held
  end
  class Other
  end
  class Q
    attr_writer :size
    def size = @size || 1
    def zed = 1
    def add(n) = n + 1
    def chain = self
    def give = yield
    def same(other) = other.equal?(self)
RUBY
SIG = <<~RBS
  class Holder
    @held: Q
    def initialize: (Q) -> void
    def held: () -> Q
  end
  class Other
    def way: () -> untyped
    def kept: () -> untyped
  end
  class Low < Q
    def low: () -> Integer
  end
  class Q
    @held: self?
    @size: Integer?
    def size: () -> Integer
    def size=: (Integer) -> Integer
    def zed: () -> Integer
    def add: (Integer) -> Integer
    def chain: () -> self
    def give: [T] () { () -> T } -> T
    def same: (self) -> bool
RBS
folder = File.expand_path(ARGV.fetch(0))
raise "#{folder} is there" if File.exist?(folder)

tool = File.expand_path(ENV.fetch("SIGFACTORY"))
FileUtils.mkdir_p(%w[lib sig].map { File.join(folder, _1) })
cases = BLOCKS.keys.product(AFTER.keys)
indent = ->(text, by) { text.lines.map { "#{" " * by}#{_1}" }.join }
code = CLASS.dup
at = []
defs = cases.each_with_index.map do |(block, after), n|
  body = "me = self\n#{BLOCKS.fetch(block)}\n#{AFTER.fetch(after).first}"
  "  def c#{n}\n#{indent.(body, 4)}\n  end\n"
end
# The blocks with a mistake planted in them, which has to stay reported.
planted = BLOCKS.transform_values { |block| block.gsub(/\.zed\b/, ".zod").gsub("me.add(", "me.odd(") }.reject { |name, block| block == BLOCKS.fetch(name) }
wrong = planted.values.each_with_index.map { |block, n| "  def w#{n}\n#{indent.("me = self\n#{block}\nnil", 4)}\n  end\n" }
defs.each { |text| at << code.lines.size + 1; code << text }
from = code.lines.size + 1
wrong_at = wrong.map { |text| (code.lines.size + 1).tap { code << text } }
code << "end\nclass Low < Q\n  def low = 3\nend\n"
File.write(File.join(folder, "lib/a.rb"), code)
signed = ENV.fetch("SIGNED", "1")
File.write(File.join(folder, "sig/a.rbs"), "#{SIG}#{cases.each_with_index.map { |(_, after), n| "  def c#{n}: () -> #{signed == "1" ? AFTER.fetch(after).last : "untyped"}\n" unless signed == "no" }.join}#{wrong.each_index.map { "  def w#{_1}: () -> untyped\n" unless signed == "no" }.join}end\n")
File.write(File.join(folder, "Steepfile"), "target(:lib) { signature \"sig\"; check \"lib\" }\n")
File.write(File.join(folder, "a.gemspec"), "Gem::Specification.new { |it| it.name = \"a\"; it.version = \"1\"; it.summary = \"a\"; it.authors = [\"a\"]; it.files = [] }\n")
load File.join(folder, "lib/a.rb")
ran = [Q, Low].flat_map { |klass| cases.each_index.reject { |n| klass.new.public_send("c#{n}"); true rescue (warn "#{cases[n].join(", ")}: #{$!.message.lines.first}"; false) } }
abort "#{ran.size} defs did not run" if ran.any?
environment = { "BUNDLE_GEMFILE" => "#{tool}/Gemfile", "BUNDLER_VERSION" => nil }
run = ->(*all) { Open3.capture2e(environment, "bundle", "exec", "ruby", "-W0", "-I#{tool}/lib", "#{tool}/exe/sigfactory", *all, chdir: folder) }
written, state = run.("rbs")
abort written unless state.success?
said, = run.("check", "--no-baseline")
File.write(File.join(folder, "said.txt"), said)
lines = said.scan(%r{lib/a\.rb:(\d+)(.*)}).map { |line, text| [line.to_i, text] }
found = lines.select { _1[0] < from }.group_by { |line, _| at.rindex { _1 <= line } }
found.sort.each { |n, all| puts "FALSE  #{cases[n].join(" / ").ljust(60)} #{all.first.last.strip[0, 120]}" }
kept = lines.select { _1[0] >= from }.map { |line, _| wrong_at.rindex { _1 <= line } }.uniq
puts "#{found.size} of #{cases.size} right defs reported; #{kept.size} of #{wrong.size} wrong defs reported, not: #{(wrong.each_index.to_a - kept).map { planted.keys[_1] }.join(", ")}"
