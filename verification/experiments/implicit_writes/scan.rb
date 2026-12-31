# frozen_string_literal: true

require_relative "translate"

gamma = %w[H_lib_ivar_frame H_lib_block_self H_rails_generated]
counts = Hash.new(0)
delta = Hash.new(0)
Dir["lib/**/*.rb"].sort.each do |path|
  source = File.read(path)
  tree = Prism.parse(source)
  raise path unless tree.success?

  counts[:files] += 1
  nodes = [tree.value]
  nodes.each do |node|
    nodes.concat(node.compact_child_nodes)
    case node
    when Prism::OptionalParameterNode, Prism::OptionalKeywordParameterNode
      counts[:defaults] += 1
      counts[:with_call] += 1 if node.value.breadth_first_search { |n| Prism::CallNode === n }
    when Prism::RescueNode
      counts[:clauses] += 1
      counts[:tests] += node.exceptions.size
      counts[node.reference.type] += 1 if node.reference
    end
  end

  stock, trial = [Sigfactory::Semantics::Translator, WithEntryWrites].map do |klass|
    klass.new(hypotheses: gamma).translate(source).havocs
  end
  counts[:stock] += stock.size
  counts[:trial] += trial.size
  stock.each { |h| delta[h.reason] -= 1 }
  trial.each { |h| delta[h.reason] += 1 }
end
p counts
p delta.reject { |_, n| n.zero? }
