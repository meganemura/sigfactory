# frozen_string_literal: true

require "tmpdir"
require "fileutils"
require_relative "yield_source"

lines = ["import YieldSource", "open Sigfactory.YieldSource"]
%i[each map tap].each do |selector|
  source = "def relay(xs); xs.#{selector} { |x| yield x }; end"
  raise source unless YieldSource.selector(source) == selector
  klass = Class.new
  klass.class_eval(source)
  receiver = [[1, 2], nil, "x"]
  seen = []
  klass.new.relay(receiver) { |x| seen << x }
  expected = selector == :tap ? [receiver] : receiver
  raise selector.to_s unless seen.size == expected.size && seen.zip(expected).all? { _1.equal?(_2) }
end
["|x,| yield x", "|(x,y)| yield x", "|x| yield xs", "|x| x = 1; yield x",
 "|x| yield x; yield x", "|x| yield *x", "|x| yield x, x", "|x| super",
 "|x| binding.local_variable_set(:x, 1); yield x", "|x| yield x.to_s"].each do |body|
  raise body if YieldSource.selector("def relay(xs); xs.each { #{body} }; end")
end
%i[each map].product([[], ["a"], ["a", "b"]], %i[keep append replace clear shift]).each do |selector, initial, edit|
  xs = initial.dup
  other = xs
  snapshots = [xs.dup]
  values = []
  xs.public_send(selector) do |x|
    values << x
    if values.size == 1
      case edit
      when :append then other << 1
      when :replace then other[1] = 1
      when :clear then other.clear
      when :shift then other.shift
      end
    end
    snapshots << xs.dup
  end
  tags = ->(row) { row.map { ["a", "b", 1].index(_1) or raise } }
  lines << "#guard scan 0 (#{snapshots.map(&tags).inspect} : List (List Nat)) == #{tags.call(values).inspect}"
end
lines << "#guard tap (7 : Nat) == [7]"
lines << "#guard forward 0 [⟨7, fun _ => 8⟩] != [7]"
Dir.mktmpdir do |dir|
  FileUtils.cp(File.join(__dir__, "YieldSource.lean"), dir)
  file = File.join(dir, "Replay.lean")
  File.write(file, lines.join("\n"))
  raise unless system({ "SIGFACTORY_LEAN_CACHE" => dir }, File.expand_path("../../bin/lean-run", __dir__), "--check", file)
end
puts "30 array histories, three identity checks and ten rejected wrappers passed"
