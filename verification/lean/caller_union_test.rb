# frozen_string_literal: true

require "tmpdir"
require "fileutils"
require_relative "../../lib/sigfactory/parameters"

engine = Sigfactory::Parameters
param = Data.define(:kind, :name)
method = engine::Method.new("Probe", "probe", [param.new("opt", "x"), param.new("req", "z")], [], false, [])
atoms = ["::String", "::Integer", "nil"]
tags = lambda do |text|
  type = RBS::Parser.parse_type(text, require_eof: true)
  arms = type.is_a?(RBS::Types::Union) ? type.types : [type]
  arms.map { atoms.index(_1.to_s) or raise text }.sort
end
choices = atoms + ["::String | nil", "untyped", :omitted, :spread]
call = lambda do |value|
  args = value == :omitted ? [] : [["literal", value == :spread ? "untyped" : value]]
  engine::Call.new("fixture", 1, "probe", "", nil, nil, [], args + [["literal", "::Integer"]], {}, value == :spread ? "*" : nil)
end
input = lambda do |value|
  case value
  when :omitted then ".omitted"
  when :spread, "untyped" then ".unknown"
  else ".supplied #{tags.call(value).inspect}"
  end
end
infer = lambda do |values|
  type, reason = engine.types(method, values.map(&call)).to_h.fetch("x")
  raise values.inspect unless type || reason
  type && tags.call(type)
end
lines = ["import CallerUnion", "open Sigfactory.CallerUnion"]
counts = Hash.new(0)
choices.first(4).repeated_permutation(2).each do |old|
  out = infer.call(old) or raise
  before = "[#{old.map(&input).join(', ')}]"
  lines << "#guard exactUnion #{out.inspect} #{before}"
  choices.each do |extra|
    current = infer.call(old + [extra])
    counts[current.nil? ? :refused : current == out ? :same : :wider] += 1
    rows = "(#{before} ++ [#{input.call(extra)}])"
    lines << "#guard exactUnion #{out.inspect} #{rows} == #{current == out}"
    lines << "#guard exactUnion #{current.inspect} #{rows}" if current
  end
end
lines << "#guard !exactUnion [0, 1] [.supplied [0]]"
lines << "#guard !exactUnion [] []"
lines << "#guard !exactUnion [] [.supplied []]"
Dir.mktmpdir do |dir|
  %w[Positionals ParameterPositions CallerUnion].each { FileUtils.cp(File.join(__dir__, "#{_1}.lean"), dir) }
  file = File.join(dir, "Replay.lean")
  File.write(file, lines.join("\n"))
  raise unless system({ "SIGFACTORY_LEAN_CACHE" => dir }, File.expand_path("../../bin/lean-run", __dir__), "--check", file)
end
p counts
