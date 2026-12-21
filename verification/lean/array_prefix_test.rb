# frozen_string_literal: true

require "tmpdir"
require "fileutils"

ops = {
  "(0, .shift)" => ->(xs, _) { xs.shift },
  "(0, .push 2)" => ->(xs, _) { xs << 2 },
  "(0, .put 0 1)" => ->(xs, _) { xs[0] = 1 },
  "(0, .put 2 2)" => ->(xs, _) { xs[2] = 2 },
  "(0, .clear)" => ->(xs, _) { xs.clear },
  "(1, .clear)" => ->(_, other) { other.clear }
}
lines = ["import ArrayPrefix", "open Sigfactory.ArrayPrefix"]
count = 0
[[], [1], [1, nil]].product(ops.keys, ops.keys).each do |left, a, b|
  outcomes = [[], [1], [nil], [2, 1], [nil, 2, 1]].map do |right|
    xs = left + right
    other = xs.dup
    alias_of_xs = xs
    [a, b].each { ops.fetch(_1).call(alias_of_xs, other) }
    raise unless xs.first == xs[0]
    Array.new(4) { xs[_1] || 0 }
  end
  view = "(replay 0 ⟨#{left.map { _1 || 0 }.inspect}, false⟩ [#{a}, #{b}])"
  outcomes.transpose.each_with_index do |values, index|
    # Witnesses that disagree force abstention. Agreement alone is
    # insufficient, so check any certified tag and allow abstention.
    lines << "#guard (read #{view} #{index}).all (fun t => (#{values.inspect} : List Nat).all (· == t))"
    count += values.size
  end
end
lines.concat([
  "#guard read (replay 0 ⟨[1], false⟩ [(0, .shift)]) 0 == none",
  "#guard read (replay 0 ⟨[1], false⟩ [(0, .push 2)]) 0 == some 1",
  "#guard read (replay 0 ⟨[], false⟩ [(0, .put 0 1)]) 0 == some 1",
  "#guard read (replay 0 ⟨[1], false⟩ [(0, .clear), (0, .put 2 2)]) 0 == some 0",
  "#guard read (replay 0 ⟨[1], false⟩ [(1, .clear)]) 0 == some 1"
])
Dir.mktmpdir do |dir|
  %w[YieldSource ArrayWrites ArrayPrefix].each { FileUtils.cp(File.join(__dir__, "#{_1}.lean"), dir) }
  file = File.join(dir, "Replay.lean")
  File.write(file, lines.join("\n"))
  raise unless system({ "SIGFACTORY_LEAN_CACHE" => dir }, File.expand_path("../../bin/lean-run", __dir__), "--check", file)
end
puts "#{count} sampled reads and five explicit decisions passed"
