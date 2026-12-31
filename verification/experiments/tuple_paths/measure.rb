# frozen_string_literal: true

require_relative "../../semantics/ivar_checker"

# This is a sensitivity measurement for a fixed source snapshot.
# A site assumption covers only the implicit conversion.
class PathTrial < Sigfactory::Semantics::Translator
  attr_accessor :stages, :limit

  def translate_node(node, nesting)
    if Prism::MultiWriteNode === node && Prism::ImplicitRestNode === node.rest &&
       (!limit || node.location.start_line <= limit)
      stage = stages.fetch(node.location.start_offset)
      return translate_node(node.value, nesting) if stage
    end
    super
  end
end

def stage_for(value)
  case value
  when Prism::CallNode
    return 1 if value.receiver.nil? && %i[write_signatures guarded_code readers].include?(value.name)
    return 1 if value.receiver&.slice == "Unsaved" && value.name == :notes
  when Prism::LocalVariableReadNode
    return 2 if value.name == :prepared
  when Prism::LocalVariableOrWriteNode
    return 3 if value.name == :guarding && value.value.name == :guard_notes
  end
  raise "unclassified site"
end

source = File.read("lib/sigfactory/cli.rb")
tree = Prism.parse(source)
raise unless tree.success?

sites = {}
queue = [tree.value]
queue.each do |node|
  queue.concat(node.compact_child_nodes)
  next unless Prism::MultiWriteNode === node && Prism::ImplicitRestNode === node.rest
  raise unless node.lefts.all? { |x| Prism::LocalVariableTargetNode === x } && node.rights.empty?

  sites[node.location.start_offset] = stage_for(node.value)
end
raise unless sites.values.tally == { 1 => 8, 2 => 2, 3 => 1 }

gamma = %w[H_lib_ivar_frame H_lib_block_self H_rails_generated]
checker = Sigfactory::Semantics::IvarChecker.new
counts = {}
plans = (0..3).map do |stage|
  t = PathTrial.new(hypotheses: gamma)
  t.stages = sites.transform_values { |minimum| stage >= minimum }
  program = t.translate_files([source])
  counts[stage.to_s] = program.havocs.size
  checker.build_result_plan(program, hypotheses: gamma, translator: t).merge("id" => stage.to_s)
end

rows = Sigfactory::Semantics::IvarChecker.run_lean_json("plans" => plans).fetch("plans")
rows.each do |row|
  id = row.fetch("id")
  results = row.fetch("results")
  typed = results.count { |result| result.fetch("types") }
  puts "stage #{id} havoc #{counts.fetch(id)} typed #{typed}/#{results.size}"
end

# Keep the audited file first so its source positions stay unchanged.
# Later files must never inherit assumptions from matching byte offsets.
limit = source.count("\n") + 1

paths = Dir["lib/**/*.rb"].sort - ["lib/sigfactory/cli.rb"]
others = paths.map { |file| File.read(file) }
[false, true].each do |enabled|
  t = PathTrial.new(hypotheses: gamma)
  t.limit = limit
  t.stages = sites.transform_values { enabled }
  program = t.translate_files([source, *others])
  puts "files #{paths.size + 1} enabled #{enabled} havoc #{program.havocs.size}"
end

require_relative "runtime"

final = rows.find { |row| row.fetch("id") == "3" }
predictions = {}
final.fetch("results").each do |result|
  next unless result.fetch("klass") == "Sigfactory::CLI" && result.fetch("types")

  name = result.fetch("method")
  raise if predictions.key?(name)

  predictions[name] = result.fetch("types")
end
check_samples(predictions)
