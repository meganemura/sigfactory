# frozen_string_literal: true

require "tmpdir"
require "fileutils"

lines = ["import ArrayWrites", "open Sigfactory.ArrayWrites",
         "def strings (x : Nat) := x == 1", "def nullable (x : Nat) := x == 1 || x == 0"]
tags = ->(xs) { xs.map { [nil, "s", 7].index(_1) or raise } }
ops = {
  ".push 2" => ->(xs) { xs << 7 },
  ".push 1" => ->(xs) { xs << "s" },
  ".put 0 2" => ->(xs) { xs[0] = 7 },
  ".put 2 1" => ->(xs) { xs[2] = "s" },
  ".put 1 0" => ->(xs) { xs[1] = nil },
  ".shift" => ->(xs) { xs.shift },
  ".clear" => ->(xs) { xs.clear }
}
counts = Hash.new(0)
[[], ["s"], [nil], [7]].repeated_permutation(2).each do |a, b|
  left, right = a.dup, b.dup
  combined = left + right
  raise if combined.equal?(left) || combined.equal?(right)
  left << 7
  right.clear
  raise unless combined == a + b
  lines << "#guard (#{tags.call(a).inspect} ++ #{tags.call(b).inspect} : List Nat) == #{tags.call(combined).inspect}"
  lines << "#guard (#{tags.call(combined).inspect} : List Nat).all strings == #{combined.all? { _1.is_a?(String) }}"
end
%i[each map].product([true, false], ops.keys, ops.keys).each do |selector, same, first, second|
  xs = ["s", "s"]
  target = same ? xs : xs.dup
  states = [tags.call(xs)]
  events = []
  reads = []
  seen = []
  xs.public_send(selector) do |item|
    reads << tags.call(xs)
    seen << item
    next unless seen.one?
    [first, second].each do |op|
      ops.fetch(op).call(target)
      events << "(#{target.equal?(xs) ? 0 : 1}, #{op})"
      states << tags.call(xs)
    end
  end
  args = "0 [1, 1] [#{events.join(', ')}]"
  lines << "#guard snapshots #{args} == #{states.inspect}"
  lines << "#guard Sigfactory.YieldSource.scan 0 (#{reads.inspect} : List (List Nat)) == #{tags.call(seen).inspect}"
  {"strings" => [1], "nullable" => [0, 1]}.each do |name, allowed|
    valid = (states.flatten - allowed).empty?
    counts[name] += 1 if valid
    raise if valid && !(tags.call(seen) - allowed).empty?
    lines << "#guard check #{name} #{args} == #{valid}"
  end
end
Dir.mktmpdir do |dir|
  %w[YieldSource ArrayWrites].each { FileUtils.cp(File.join(__dir__, "#{_1}.lean"), dir) }
  file = File.join(dir, "Replay.lean")
  File.write(file, lines.join("\n"))
  raise unless system({ "SIGFACTORY_LEAN_CACHE" => dir }, File.expand_path("../../bin/lean-run", __dir__), "--check", file)
end
puts "196 histories: #{counts.inspect}"
