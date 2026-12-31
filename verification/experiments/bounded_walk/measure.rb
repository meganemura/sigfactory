# frozen_string_literal: true

require "prism"

def subtree_sizes(root, controls)
  nodes = [root]
  nodes.each { |node| nodes.concat(node.compact_child_nodes) }
  sizes = {}.compare_by_identity
  nodes.reverse_each do |node|
    children = node.compact_child_nodes
    sizes[node] = 1 + children.sum { |child| sizes.fetch(child) }
    next if children.empty?

    duplicate = children + [children.first]
    raise "unexpected child size" unless duplicate.all? { |child| sizes.fetch(child) < sizes.fetch(node) }
    raise "duplicate passed" if duplicate.sum { |child| sizes.fetch(child) } < sizes.fetch(node)

    controls[:duplicates] += 1
  end
  raise "root size mismatch" unless sizes.fetch(root) == nodes.size

  sizes
end

def visit(root, sizes, mode, predicate)
  initial = sizes.fetch(root)
  remaining = initial
  queue = [root]
  seen = 0
  stop = predicate == :any?
  hit = false
  result = queue.public_send(predicate) do |node|
    children = node.compact_child_nodes
    case mode
    when :omit_nil
      children = [] if node.is_a?(Prism::CallNode) && node.name == :nil?
    when :omit_defs
      children = children.reject { |child| child.is_a?(Prism::DefNode) }
    end
    drop = sizes.fetch(node) - children.sum { |child| sizes.fetch(child) }
    raise "no decrease" unless drop.positive?

    remaining -= drop
    seen += 1
    raise "visit bound exceeded" unless remaining >= 0 && seen + remaining <= initial

    queue.concat(children)
    hit = mode == :first_call && node.is_a?(Prism::CallNode)
    hit ? stop : !stop
  end
  raise "wrong result" unless result == (hit ? stop : !stop)
  raise "pending size mismatch" unless remaining == queue.drop(seen).sum { |node| sizes.fetch(node) }
  raise "unfinished traversal" unless hit || remaining.zero?
  raise "full traversal missed nodes" if mode == :full && seen != initial

  seen
end

paths = Dir["lib/**/*.rb"].sort
abort "run from the repository root" if paths.empty?
controls = Hash.new(0)
totals = Hash.new(0)
paths.each do |path|
  parsed = Prism.parse_file(path)
  abort path unless parsed.success?
  root = parsed.value
  sizes = subtree_sizes(root, controls)
  [:full, :omit_nil, :omit_defs, :first_call].each do |mode|
    visits = [:any?, :all?].map { |predicate| visit(root, sizes, mode, predicate) }
    raise path unless visits.first == visits.last

    totals[mode] += visits.first
  end
end
p files: paths.size, visits_per_predicate: totals, controls: controls
