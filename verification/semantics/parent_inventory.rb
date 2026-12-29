# frozen_string_literal: true

require_relative "../../lib/sigfactory/core/line_plan_builder"

# A reflected nearest named parent may hide anonymous ancestors. This
# experiment explicitly assumes a stable direct edge, including its reach
# and dispatch consequences. The ordinary translator still refuses it.
module ParentInventory
  extend self

  def locations(texts)
    locations = Hash.new { |h, k| h[k] = [] }
    offset = 0
    texts.keys.sort.each do |path|
      source = texts.fetch(path)
      parsed = Prism.parse(source)
      raise "unreadable source" unless parsed.success?
      pending = [[parsed.value, []]]
      until pending.empty?
        node, nesting = pending.pop
        if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
          raw = node.constant_path.slice
          outer = nesting
          nesting = raw.start_with?("::") ? [raw.delete_prefix("::")] : nesting + [raw]
          if node.is_a?(Prism::ClassNode) && (parent = node.superclass)
            line = parent.location.start_line
            locations[offset + line] << [path, line, nesting.join("::"), outer, parent]
          end
        end
        node.compact_child_nodes.each { |child| pending << [child, nesting] }
      end
      offset += source.count("\n") + 1
    end
    locations
  end

  def resolve(texts, program, observations)
    sites = locations(texts)
    edges = {}
    premises = []
    classes = program.classes.group_by(&:name)
    remaining = program.havocs.reject do |h|
      next false unless h.reason == "unresolved_superclass" && sites[h.line].one?

      path, line, owner, outer, parent = sites[h.line].first
      next false unless parent.is_a?(Prism::ConstantReadNode) || parent.is_a?(Prism::ConstantPathNode)
      next false unless parent.slice.match?(/\A[A-Z]\w*(?:::[A-Z]\w*)*\z/)
      next false unless classes.fetch(owner, []).one? && classes.fetch(owner).first.superclass == parent.slice

      names = observations.fetch(owner, []).uniq
      next false unless names.one? && names.first && names.first != owner
      next false unless classes.key?(names.first)

      candidates = (0..outer.size).map { |n| (outer.take(n) + [parent.slice]).join("::") }
      next false unless candidates.include?(names.first)

      edges[owner] = names.first
      premises << "H_direct_parent_and_dispatch:#{path}:#{line}:#{owner}<#{names.first}"
      true
    end
    return [program, []] if edges.empty?

    classes = program.classes.map { |c| edges.key?(c.name) ? c.with(superclass: edges.fetch(c.name)) : c }
    witness = Sigfactory::Semantics::Ext.new(hyps: premises, recv: nil, args: [], blk: nil)
    [program.with(classes:, havocs: remaining, top_level: program.top_level + [witness]), premises]
  end
end
