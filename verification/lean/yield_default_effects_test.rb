# frozen_string_literal: true

# Only execute fixed synthetic defaults. The trace records entry even
# when two bindings would have the same method return.
require "tmpdir"
require "fileutils"

def omitted
  yield
end

def supplied
  yield nil
end

def observe(variant, initial, expression)
  # All default expressions below use these lexical bindings.
  state = initial
  events = []
  entry = nil
  block = eval("proc { |x = (#{expression})| entry = x.nil? ? 0 : x }", binding) # rubocop:disable Security/Eval
  begin
    send(variant, &block)
    raise "missing entry" unless entry
    label = ".enter (.bound [#{entry}])"
  rescue ArgumentError
    raise "raised after entry" unless entry.nil?
    label = ".raised"
  end
  "⟨#{label}, #{state}, #{events.inspect}⟩"
end

expressions = {
  "nil" => "(.value 0)",
  "1" => "(.value 1)",
  "state.zero? ? nil : (state = 1; nil)" => "(.ifZero (.value 0) (.assign 1 (.value 0)))",
  "raise ArgumentError" => ".fail",
  "state.zero? ? nil : (events << 1; raise ArgumentError)" => "(.ifZero (.value 0) (.log 1 .fail))"
}
actions = {
  "state = 0" => "assign 0",
  "state = 2" => "assign 2",
  "events << 1" => "log 1",
  "events << 2" => "log 2"
}
lines = ["import YieldDefaultEffects", "open Sigfactory.YieldDefaultEffects"]
counts = Hash.new(0)
(0..2).each do |length|
  actions.keys.repeated_permutation(length) do |steps|
    expressions.each do |last, core|
      source = (steps + [last]).join("; ")
      term = steps.reverse_each.reduce(core) { |rest, op| "(.#{actions.fetch(op)} #{rest})" }
      [0, 1, 2, 3].each do |initial|
        before = observe(:omitted, initial, source)
        after = observe(:supplied, initial, source)
        counts[before == after ? :same : :changed] += 1
        lines << "#guard run #{term} #{initial} == #{before}"
        lines << "#guard explicitNil #{initial} == #{after}"
        lines << "#guard unchanged #{initial} #{term} #{initial} == #{before == after}"
      end
    end
  end
end
Dir.mktmpdir do |dir|
  %w[YieldNilDiff YieldDefaultEffects].each { FileUtils.cp(File.join(__dir__, "#{_1}.lean"), dir) }
  file = File.join(dir, "Replay.lean")
  File.write(file, lines.join("\n"))
  raise unless system({ "SIGFACTORY_LEAN_CACHE" => dir }, File.expand_path("../../bin/lean-run", __dir__), "--check", file)
end
p counts
