# frozen_string_literal: true

# What the checkers say of callers when a method that always raises is
# written `-> bot`. Each caller runs in Ruby to its end, and in most the code
# after the call is alive: a rescue, a block that a library runs and rescues,
# a block that is never run, a break. The same callers are checked with
# `-> untyped`, and only what `bot` adds or takes away is printed:
#
#   refused   a line that runs is refused with bot alone
#   silent    a planted mistake in code that is alive is found with untyped
#             alone
#
#   CHECKERS="scarp steep" ruby callers.rb FOLDER      in sigfactory's bundle
require "fileutils"; require "open3"; require "json"
DEFS = <<~R
  class Halt < StandardError; end
  class Desk
    def fail!(text = "x") = raise(Halt, text)
    def yields!(text = nil) = raise(Halt, text || yield.to_s)
    def self.halt!(text = "x") = raise(Halt, text)
    def stop! = raise(StopIteration)
    def kept(*) = 1
    def transaction = (yield rescue nil)
    def none = nil
    def text = "ab"
R
# Every body gives a String from `go`, and `name` is a String or nil.
CALLERS = {
  "a guard" => "name = maybe\nfail! if name.nil?\nname.upcase", "a guard by unless" => "name = maybe\nunless name\n  fail!\nend\nname.upcase", "an or" => "name = maybe || fail!\nname.upcase", "a low or" => "name = maybe or fail!\nname.upcase", "a branch" => "name = maybe ? text : fail!\nname.upcase",
  "a case" => "name = case text when \"ab\" then \"cd\" else fail! end\nname.upcase", "a pattern" => "name = case [1]\nin [1] then \"cd\"\nelse fail!\nend\nname.upcase", "a rescue" => "name = begin\n  fail!\nrescue Halt\n  \"cd\"\nend\nname.upcase", "a rescue modifier" => "name = (fail! rescue \"cd\")\nname.upcase", "a rescue with an error's name" => "begin\n  fail!\nrescue Halt => e\n  e.message.upcase\nend",
  "after a rescue" => "begin\n  fail!\nrescue Halt\n  nil\nend\ntext.upcase", "an ensure" => "begin\n  fail!\nensure\n  kept(1)\nend rescue text.upcase", "a write in a rescue" => "name = nil\nbegin\n  name = text\n  fail!\nrescue Halt\n  name = name.to_s\nend\nname.upcase", "a write before it" => "name = nil\nbegin\n  name = 1\n  fail!\nrescue Halt\n  name = \"cd\"\nend\nname.upcase",
  "an else" => "begin\n  1\nrescue Halt\n  fail!\nelse\n  text\nend.upcase", "a retry" => "n = 0\nbegin\n  n += 1\n  fail! if n < 2\n  text.upcase\nrescue Halt\n  retry\nend",
  "a fetch" => "{ a: text }.fetch(:a) { fail! }.upcase", "a fetch of a list" => "[text].fetch(0) { fail! }.upcase", "ENV" => "ENV.fetch(\"PATH\") { fail! }.upcase", "a hash's default" => "all = Hash.new { |_, k| fail!(k.to_s) }\nall[:a] = text\nall[:a].upcase", "a hash's default, stored" => "all = Hash.new { |_, k| fail!(k.to_s) }\nall.store(:a, text)\nall.fetch(:a).upcase",
  "a hash's default with a memo" => "all = Hash.new { |inner, k| inner[k] = k == :b ? fail! : text }\nall[:a].upcase", "a list's map" => "all = [].map { fail! }\nall << text\nall.first.upcase", "a list's map of a type" => "all = text.lines.map { |line| line.empty? ? fail! : line }\nall.first.upcase", "a map that never runs" => "all = [].map { fail! }\nall.size.to_s.upcase",
  "a list's new" => "all = Array.new(0) { fail! }\nall.push(text)\nall.fetch(0).upcase", "a lambda" => "stop = -> { fail! }\nstop.call rescue text.upcase", "a lambda never called" => "stop = ->(line) { fail!(line) }\nkept(stop)\ntext.upcase", "a proc" => "stop = proc { fail! }\nkept(stop)\ntext.upcase", "a method object" => "stop = method(:fail!)\nkept(stop)\ntext.upcase",
  "a block of the app that rescues" => "transaction { fail! }\ntext.upcase", "a block's value of the app" => "row = transaction { fail! }\nkept(row)\ntext.upcase", "a thread" => "Thread.new { Thread.current.report_on_exception = false; fail! }.join rescue text.upcase", "a loop that ends" => "loop { stop! }\ntext.upcase", "a loop's value" => "row = loop { stop! }\nkept(row)\ntext.upcase", "a catch" => "catch(:a) { text ? throw(:a) : fail! }\ntext.upcase",
  "a catch's value" => "row = catch(:a) { text ? throw(:a, \"cd\") : fail! }\nrow.upcase", "each of none" => "[].each { fail! }\ntext.upcase", "find of none" => "row = [].find { fail! }\nkept(row)\ntext.upcase", "inject of none" => "[].inject(text) { fail! }.upcase", "inject of none, a number" => "([].sum { fail! }).to_s.upcase", "tap of none" => "nil&.tap { fail! }\ntext.upcase", "times of none" => "0.times { fail! }\ntext.upcase",
  "a safe call" => "none&.fail!\ntext.upcase", "a memo" => "@row ||= (fail! rescue text)\n@row.upcase", "a write to an instance variable" => "(@name = fail!) rescue 1\n@name = text\n@name.upcase", "a write of a local" => "name = nil\n(name = fail!) rescue 1\nname = text if name.nil?\nname.upcase", "an operator write" => "name = maybe\nname ||= fail!\nname.upcase",
  "a break out of its block" => "row = yields! { break \"cd\" }\nrow.upcase", "a break with nothing" => "yields! { break }\ntext.upcase", "a next in its block" => "(yields! { next \"cd\" }) rescue text.upcase", "an argument" => "kept(fail!) rescue text.upcase", "a receiver" => "fail!.upcase rescue text.upcase", "a string" => "\"\#{fail!}\" rescue text.upcase", "a list" => "[fail!] rescue text.upcase", "a return" => "return fail! rescue text.upcase",
  "a while" => "while text.empty?\n  fail!\nend\ntext.upcase", "an until" => "until text\n  fail!\nend\ntext.upcase", "a while of it" => "n = 0\nwhile n < 1\n  n += 1\n  begin\n    fail!\n  rescue Halt\n    next\n  end\nend\ntext.upcase", "a condition" => "(fail! ? 1 : 2) rescue text.upcase", "a not" => "(!fail!) rescue text.upcase", "an and" => "text.empty? && fail!\ntext.upcase", "a class's own" => "name = maybe\nDesk.halt! unless name\nname.upcase",
  "a multiple write" => "a, b = (fail! rescue [text, 1])\nkept(b)\na.upcase", "a block's early exit" => "row = [1].each { |x| break text if x == 1; fail! }\nrow.to_s.upcase", "a yield" => "each_one { |x| x ? kept(x) : fail! }\ntext.upcase", "an if at the end" => "row = if text.empty? then fail! else text end\nrow.upcase", "a suppressed one" => "suppress { fail! }\ntext.upcase", "an enumerator" => "all = Enumerator.new { |y| y << text; fail! }\nall.first.upcase"
}.freeze
def file(mistake) = "#{DEFS}  def maybe = text\n  def each_one = yield(1)\n  def suppress = (yield rescue nil)\n" + CALLERS.each_with_index.map { |(_, body), i| "  def go_#{i}\n#{"    @row = nil\n    @name = nil\n" if body.include?("@")}#{body.gsub(/^/, "    ")}#{"\n    text.nme_#{i}" if mistake}\n  end\n" }.join + "end\n"
def sig(type) = "class Halt < StandardError\nend\nclass Desk\n  @row: untyped\n  @name: untyped\n  def fail!: (?untyped) -> #{type}\n  def yields!: (?untyped) ?{ (?) -> untyped } -> #{type}\n  def self.halt!: (?untyped) -> #{type}\n  def stop!: () -> #{type}\n  def kept: (*untyped) -> ::Integer\n  def transaction: [T] () { () -> T } -> (T | nil)\n  def none: () -> Desk?\n  def text: () -> ::String\n  def maybe: () -> ::String?\n  def each_one: () { (?) -> untyped } -> untyped\n  def suppress: () { () -> untyped } -> untyped\n" + CALLERS.each_index_sig + "end\n"
class Hash; def each_index_sig = size.times.map { "  def go_#{_1}: () -> untyped\n" }.join; end
root = File.expand_path(ARGV.fetch(0)); FileUtils.mkdir_p(File.join(root, "lib")); FileUtils.mkdir_p(File.join(root, "sig"))
File.write(File.join(root, "Steepfile"), "target(:lib) { signature \"sig\"; check \"lib\"; configure_code_diagnostics(Steep::Diagnostic::Ruby.default) }\n")
out, = Open3.capture2e("ruby", "-W0", "-e", "#{file(false)}\n#{CALLERS.size}.times { |i| v = (Desk.new.public_send(\"go_\#{i}\") rescue \"RAISED \#{$!.class} \#{$!.message}\"); puts \"\#{i} \#{v.is_a?(String) ? v : \"GAVE \#{v.inspect}\"}\" }")
names = CALLERS.keys
out.lines.each { |line| i, said = line.split(" ", 2); puts "not a case: #{names[i.to_i]}: #{said}" if said =~ /RAISED|GAVE/ || i !~ /\A\d+\z/ }
ENV.fetch("CHECKERS", "scarp steep").split.each do |checker|
  said = %w[untyped bot].product([false, true]).to_h do |type, mistake|
    text = file(mistake); File.write(File.join(root, "lib/desk.rb"), text); File.write(File.join(root, "sig/desk.rbs"), sig(type))
    starts = text.lines.each_with_index.filter_map { |line, i| [i + 1, $1.to_i] if line =~ /def go_(\d+)/ }
    output, = Open3.capture2e("bundle", "exec", checker, "check", chdir: root)
    found = output.scan(%r{lib/desk\.rb:(\d+):\d+: \[(\w+)\] (.*)}).map { |line, level, words| [names[starts.reverse.find { _1.first <= line.to_i }&.last || 0], level, words] }
    warn output.lines.last(3).join if found.empty? && output !~ /No type error/i
    [[type, mistake], found]
  end
  puts "#{checker}: #{CALLERS.size} callers"
  names.each_with_index do |name, i|
    (said[["bot", false]].select { _1.first == name } - said[["untyped", false]]).each { |_, level, words| puts "  refused  #{name}: [#{level}] #{words}" }
    puts "  silent   #{name}" if said[["untyped", true]].any? { _1.last.include?("nme_#{i}`") } && said[["bot", true]].none? { _1.last.include?("nme_#{i}`") }
    puts "  no plant #{name}" if said[["untyped", true]].none? { _1.last.include?("nme_#{i}`") }
    gone = said[["untyped", false]].select { _1.first == name } - said[["bot", false]]
    gone.each { |_, level, words| puts "  cured    #{name}: [#{level}] #{words}" }
  end
end
