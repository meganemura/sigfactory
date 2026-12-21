# frozen_string_literal: true

require "tmpdir"
require "fileutils"
require_relative "yield_guard"

lines = ["import YieldGuard", "open Sigfactory.YieldGuard"]
safe = 0
parts = ["nil", "return", "yield x", "yield x if block_given?", "return unless block_given?"]
parts.repeated_permutation(3).each do |yes, no, tail|
  source = "def relay(x); if block_given?; #{yes}; else; #{no}; end; #{tail}; end"
  body = YieldGuard.extract(source) or raise source
  klass = Class.new
  klass.class_eval(source)
  relay = klass.new.method(:relay)
  value = Object.new
  trace = []
  relay.call(value) { |v| trace << v }
  raise unless trace.all? { _1.equal?(value) }
  quiet = begin
    relay.call(value)
    true
  rescue LocalJumpError => e
    raise unless e.reason == :noreason
    false
  end
  safe += 1 if quiet
  lines << "#guard quiet #{body} true == #{quiet}"
  lines << "#guard attempts true #{body} 0 == #{trace.length}"
end
["yield x if flag", "yield x if other.block_given?", "yield x if block_given?(1)",
 "return yield x", "yield *x", "yield x, x", "x = nil; yield x",
 "begin; return; ensure; yield x; end", "super", "yield x if block_given? { nil }"].each do |stmt|
  raise stmt if YieldGuard.extract("def relay(x); #{stmt}; end")
end
# This method has identical guard syntax, but dispatch breaks the premise.
klass = Class.new do
  def block_given? = true
  def relay(x)
    yield x if block_given?
  end
end
begin
  klass.new.relay(1)
  raise "override did not invalidate guard"
rescue LocalJumpError
end
Dir.mktmpdir do |dir|
  %w[YieldSource YieldOutput YieldGuard].each { FileUtils.cp(File.join(__dir__, "#{_1}.lean"), dir) }
  file = File.join(dir, "Replay.lean")
  File.write(file, lines.join("\n"))
  raise unless system({ "SIGFACTORY_LEAN_CACHE" => dir }, File.expand_path("../../bin/lean-run", __dir__), "--check", file)
end
puts "#{safe}/125 safe without a block, 10 unsupported forms and override checked"
