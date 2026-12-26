# frozen_string_literal: true

# Run only the synthetic source written by sample.rb. Check every observed
# call and return against the corresponding emitted RBS slot.
require "rbs"
require "rbs/test"
require "json"
source = File.expand_path("lib/sample.rb")
require source
env = RBS::Environment.from_loader(RBS::EnvironmentLoader.new).resolve_type_names
checker = RBS::Test::TypeCheck.new(self_class: Object, builder: RBS::DefinitionBuilder.new(env: env), sample_size: 100, unchecked_classes: [])
ARGV.each do |path|
  data = JSON.parse(File.read(path))
  values = Hash.new { |h, k| h[k] = [] }
  trace = TracePoint.new(:call, :return) do |tp|
    next unless tp.path == source
    label = "#{tp.defined_class}##{tp.method_id}"
    if tp.event == :call
      values[["parameters", label]] << tp.binding.local_variable_get(:x) if tp.method_id.to_s.start_with?("pass")
    else
      values[["methods", label]] << tp.return_value
    end
  end
  trace.enable { 24.times { |i| Object.const_get("Box#{i}").new.read } }
  abort unless values.size == data.size
  p data.map { |kind,name,_,types|
    next :untyped unless types
    ok = values.fetch([kind, name]).all? { |v| types.any? { checker.value(v, RBS::Parser.parse_type(_1, require_eof: true)) } }
    ok ? :ok : :wrong
  }.tally
end
