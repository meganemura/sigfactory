# frozen_string_literal: true

# Observe only parameter bindings or failure to enter the block.
require "tmpdir"
require "fileutils"

def before_edit
  yield
end

def after_edit
  yield nil
end

def observe(name, block)
  values = send(name, &block)
  ".bound #{values.map { _1.nil? ? 0 : 1 }.inspect}"
rescue LocalJumpError
  raise if block
  ".missingBlock"
rescue ArgumentError
  raise unless block&.lambda?
  ".arityError"
end

pairs = {
  ".missing" => nil, ".ignore" => proc { [] }, ".one" => proc { |x| [x] },
  ".rest" => proc { |*xs| xs }, "(.optional 0)" => proc { |x = nil| [x] },
  "(.optional 1)" => proc { |x = 1| [x] }, ".strictZero" => -> { [] }, ".strictOne" => ->(x) { [x] }
}
lines = ["import YieldNilDiff", "open Sigfactory.YieldNilDiff"]
same = 0
pairs.each do |kind, block|
  a = observe(:before_edit, block)
  b = observe(:after_edit, block)
  same += 1 if a == b
  lines << "#guard bind #{kind} none == #{a}"
  lines << "#guard bind #{kind} (some 0) == #{b}"
  lines << "#guard preserves #{kind} == #{a == b}"
end

# Same binding, different effect. This intentionally exceeds the theorem.
count = 0
effect = proc { |x = (count += 1; nil)| x }
raise unless before_edit(&effect).nil? && count == 1
raise unless after_edit(&effect).nil? && count == 1

Dir.mktmpdir do |dir|
  FileUtils.cp(File.join(__dir__, "YieldNilDiff.lean"), dir)
  file = File.join(dir, "Replay.lean")
  File.write(file, lines.join("\n"))
  raise unless system({ "SIGFACTORY_LEAN_CACHE" => dir }, File.expand_path("../../bin/lean-run", __dir__), "--check", file)
end
puts "#{same} equal observations, #{pairs.size - same} changed, one excluded side effect"
