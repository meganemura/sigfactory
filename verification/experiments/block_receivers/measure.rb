# frozen_string_literal: true

require_relative "../../semantics/ivar_checker"

# Count only syntactic bindings, without assuming a particular yield
# contract, collection class, field type or absence of reassignment.
def binding_kind(node, scopes)
  receiver = node.receiver
  return :other unless Prism::LocalVariableReadNode === receiver

  scope = scopes[receiver.depth]
  return :other unless Prism::BlockNode === scope

  params = scope.parameters
  if Prism::NumberedParametersNode === params
    return receiver.name == :_1 && params.maximum == 1 ? :numbered : :other
  end
  return :other unless Prism::BlockParametersNode === params && params.parameters

  all = params.parameters.compact_child_nodes
  return :other unless all.any? { |n| Prism::RequiredParameterNode === n && n.name == receiver.name }

  all.size == 1 ? :single : :multiple
end

def sites(source)
  tree = Prism.parse(source)
  raise unless tree.success?

  queue = [[tree.value, []]]
  found = {}
  queue.each do |node, scopes|
    case node
    when Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode
      scopes = []
    when Prism::BlockNode, Prism::LambdaNode
      scopes = [node, *scopes]
    when Prism::CallNode
      if node.name == :method && !node.arguments && !node.block
        found[node.location.start_offset] = binding_kind(node, scopes)
      end
    end
    node.compact_child_nodes.each { |child| queue << [child, scopes] }
  end
  found
end

class BlockTrial < Sigfactory::Semantics::Translator
  attr_accessor :allowed

  def core_meta_reason(node)
    return nil if node.name == :method && allowed.key?(node.location.start_offset)

    super
  end
end

gamma = %w[H_lib_ivar_frame H_lib_block_self H_rails_generated]
checker = Sigfactory::Semantics::IvarChecker.new
categories = %i[other single numbered multiple]
counts = Hash.new(0)
plans = []
Dir["lib/**/*.rb"].sort.each_with_index do |file, index|
  source = File.read(file)
  stock = Sigfactory::Semantics::Translator.new(hypotheses: gamma).translate_files([source])
  next unless stock.havocs.map(&:reason).uniq == ["core_meta:method"]

  kinds = sites(source)
  kinds.each_value { |kind| counts[kind] += 1 }
  categories.each_index do |stage|
    trial = BlockTrial.new(hypotheses: gamma)
    trial.allowed = kinds.select { |_, kind| categories.index(kind) <= stage }
    program = trial.translate_files([source])
    next unless program.havocs.empty?

    plan = checker.build_result_plan(program, hypotheses: gamma, translator: trial)
    plans << plan.merge("id" => "#{stage}/#{index}")
    break
  end
end
p counts
totals = Array.new(categories.size) { [0, 0, 0] }
plans.each_slice(5) do |batch|
  rows = Sigfactory::Semantics::IvarChecker.run_lean_json("plans" => batch).fetch("plans")
  raise unless rows.map { |r| r.fetch("id") }.sort == batch.map { |p| p.fetch("id") }.sort

  rows.each do |row|
    stage = row.fetch("id").split("/").first.to_i
    results = row.fetch("results")
    totals[stage][0] += 1
    totals[stage][1] += results.size
    totals[stage][2] += results.count { |r| r.fetch("types") }
  end
end
categories.zip(totals).each { |kind, row| puts "#{kind} #{row.join(' ')}" }
