# frozen_string_literal: true

require "tmpdir"
require "fileutils"
require_relative "yield_relay"

lines = ["import YieldRelay", "open Sigfactory.YieldRelay Sigfactory.YieldGuard"]
protected_count = 0
%i[each map tap].each do |selector|
  call = "xs.#{selector} { |x| yield x }"
  ["nil", "return", call].repeated_permutation(3).each do |yes, no, tail|
    next unless [yes, no, tail].include?(call)
    source = "def relay(xs); if block_given?; #{yes}; else; #{no}; end; #{tail}; end"
    name, body = YieldRelay.extract(source)
    raise source unless name == selector && body
    klass = Class.new
    klass.class_eval(source)
    method = klass.new.method(:relay)
    omissions = [[], [0, 1]].map do |xs|
      chunk = selector == :tap ? [2] : xs
      chunks = [chunk, chunk]
      seen = []
      method.call(xs) { |x| seen << (x.equal?(xs) ? 2 : x) }
      lines << "#guard relay true #{body} #{chunks.inspect} == #{seen.inspect}"
      quiet = begin
        method.call(xs)
        true
      rescue LocalJumpError => e
        raise unless e.reason == :noreason
        false
      end
      lines << "#guard (relay false #{body} #{chunks.inspect}).isEmpty == #{quiet}"
      quiet
    end
    protected_count += 1 if omissions.all?
    lines << "#guard quiet #{body} true == #{omissions.all?}"
  end
end
["yield xs", "xs.map { |x| yield x }; xs.tap { |x| yield x }",
 "xs.each { |x| yield xs }", "other.each { |x| yield x }",
 "xs.each { |x| yield x }; yield xs", "xs.each { |x| yield x if block_given? }"].each do |stmt|
  raise stmt if YieldRelay.extract("def relay(xs); #{stmt}; end")
end
Dir.mktmpdir do |dir|
  %w[YieldSource YieldOutput YieldGuard YieldRelay].each { FileUtils.cp(File.join(__dir__, "#{_1}.lean"), dir) }
  file = File.join(dir, "Replay.lean")
  File.write(file, lines.join("\n"))
  raise unless system({ "SIGFACTORY_LEAN_CACHE" => dir }, File.expand_path("../../bin/lean-run", __dir__), "--check", file)
end
puts "#{protected_count}/57 protected, 6 unsupported forms rejected"
