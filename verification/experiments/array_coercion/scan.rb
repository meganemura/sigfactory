# frozen_string_literal: true

require "prism"

counts = Hash.new(0)
Dir["lib/**/*.rb"].sort.each do |file|
  tree = Prism.parse_file(file)
  raise unless tree.success?

  queue = [[tree.value, nil]]
  queue.each do |node, parent|
    node.compact_child_nodes.each { |child| queue << [child, node] }
    next unless Prism::MultiWriteNode === node

    counts[:total] += 1
    literal = [Prism::ArrayNode, Prism::StringNode, Prism::IntegerNode, Prism::NilNode].any? do |type|
      type === node.value
    end
    counts[:literal] += 1 if literal
    if Prism::ImplicitRestNode === node.rest
      counts[:implicit] += 1
      counts[:implicit_literal] += 1 if literal
    end
    counts[:nested] += 1 unless Prism::StatementsNode === parent
    counts[:last] += 1 if Prism::StatementsNode === parent && parent.body.last.equal?(node)
  end
end
p counts
