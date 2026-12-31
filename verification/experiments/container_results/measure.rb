# frozen_string_literal: true

require_relative "../../semantics/ivar_checker"

class ExternalMethod < Sigfactory::Semantics::Translator
  def core_meta_reason(node)
    return nil if node.name == :method && !node.arguments && !node.block

    super
  end
end

def shape(node)
  case node
  when Prism::StatementsNode then shape(node.body.last)
  when Prism::ArrayNode
    return :splat if node.elements.any? { |e| Prism::SplatNode === e }

    [:array, node.elements.size]
  when Prism::HashNode then [:hash, node.elements.map { |e| e.key.slice }]
  when Prism::IfNode
    [:choice, shape(node.statements), shape(node.subsequent)]
  when Prism::ElseNode then shape(node.statements)
  when Prism::InstanceVariableReadNode then :field
  else :other
  end
end

def lookup(file, result)
  tree = Prism.parse_file(file)
  raise unless tree.success?

  queue = [[tree.value, []]]
  matches = []
  queue.each do |node, scope|
    case node
    when Prism::ClassNode, Prism::ModuleNode
      scope = scope + [node.constant_path.slice]
    when Prism::DefNode
      if node.receiver.nil? && scope.join("::") == result.fetch("klass") && node.name.to_s == result.fetch("method")
        matches << shape(node.body)
      end
    end
    node.compact_child_nodes.each { |child| queue << [child, scope] }
  end
  raise [file, matches].inspect unless matches.one?

  matches.first
end

def flush(plans, files, counts)
  return if plans.empty?

  rows = Sigfactory::Semantics::IvarChecker.run_lean_json("plans" => plans).fetch("plans")
  rows.each do |row|
    file, group = files.delete(row.fetch("id")) { raise }
    row.fetch("results").each do |result|
      counts[[group, :total]] += 1
      tags = result.fetch("types")
      next unless tags

      counts[[group, :typed]] += 1
      next unless (tags & %w[array hash]).any?

      counts[[group, tags, lookup(file, result)]] += 1
    end
  end
  raise unless files.empty?

  plans.clear
end

gamma = %w[H_lib_ivar_frame H_lib_block_self H_rails_generated]
checker = Sigfactory::Semantics::IvarChecker.new
counts = Hash.new(0)
plans = []
files = {}
Dir["lib/**/*.rb"].sort.each_with_index do |file, index|
  source = File.read(file)
  translator = Sigfactory::Semantics::Translator.new(hypotheses: gamma)
  program = translator.translate_files([source])
  group = :ordinary
  unless program.havocs.empty?
    next unless program.havocs.map(&:reason).uniq == ["core_meta:method"]

    translator = ExternalMethod.new(hypotheses: gamma)
    program = translator.translate_files([source])
    group = :conditional
  end
  counts[[group, :files]] += 1
  plan = checker.build_result_plan(program, hypotheses: gamma, translator: translator)
  next if plan.fetch("queries").empty?

  files[index.to_s] = [file, group]
  plans << plan.merge("id" => index.to_s)
  flush(plans, files, counts) if plans.size >= 32
end
flush(plans, files, counts)
counts.each { |key, n| p [key, n] }
