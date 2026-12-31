# frozen_string_literal: true

require "parser/ruby34"

def selected(node, parent)
  return node if node.type == :op_asgn
  return node.children[1] if node.children[1]
  return unless parent && %i[or_asgn and_asgn].include?(parent.type)

  parent.children[1]
end

def observe(root, counts)
  queue = [[root, nil]]
  queue.each do |node, parent|
    next unless node.is_a?(Parser::AST::Node)

    node.children.each { |child| queue << [child, node] }
    case node.type
    when :op_asgn
      next unless node.children.first.type == :ivasgn
    when :ivasgn, :lvasgn
      second = node.children[1]
      raise unless second.nil? || second.is_a?(Parser::AST::Node)
    else
      next
    end
    result = selected(node, parent)
    raise unless result.nil? || result.is_a?(Parser::AST::Node)

    origin = if result.nil?
               :missing
             elsif result.equal?(node)
               :self
             elsif result.equal?(node.children[1])
               :child
             else
               raise unless result.equal?(parent.children[1])

               :parent
             end
    counts[[node.type, origin]] += 1
  end
end

counts = Hash.new(0)
files = Dir["lib/**/*.rb"].sort
files.each do |path|
  buffer = Parser::Source::Buffer.new(path)
  buffer.raw_source = File.binread(path)
  parser = Parser::Ruby34.new
  parser.diagnostics.all_errors_are_fatal = true
  observe(parser.parse(buffer), counts)
end
raise unless selected(Parser::Ruby34.parse("thing.name"), nil) == :name

puts "files=#{files.size} observations=#{counts.values.sum}"
counts.sort.each { |key, n| puts "#{key.join('/')}=#{n}" }

# Cover missing, node, other truthy and false for each slot independently.
ast = Parser::AST::Node.new(:int, [1])
slots = [nil, ast, :name, false]
cases = 0
[true, false].repeated_permutation(2) do |op, logical|
  slots.product(slots).each do |child, fallback|
    target = Parser::AST::Node.new(op ? :op_asgn : :ivasgn, [:@x, child])
    parent = Parser::AST::Node.new(logical ? :or_asgn : :begin, [target, fallback])
    result = selected(target, parent)
    expected = op || child.equal?(ast) || (!child && (!logical || fallback.nil? || fallback.equal?(ast)))
    raise unless expected == (result.nil? || result.is_a?(Parser::AST::Node))

    cases += 1
  end
end
puts "slot combinations=#{cases}"
