# frozen_string_literal: true

require_relative "dominance"

module Chain
  class Locals < Source
    include StatementOrder
    attr_reader :replaced

    def build
      @replaced = []
      @values = {}
      @parents = {}
      defs.each_value do |bodies|
        next unless bodies.one?
        nodes = ResponseRoute.nodes(bodies.first)
        next if nodes.grep(Prism::CallNode).any? { Requirements::REFLECTION.include?(_1.name) }
        nodes.each { |node| node.compact_child_nodes.each { @parents[_1] = node } }
        writes = nodes.select { _1.class.name.match?(/LocalVariable.*(?:Write|Target)Node/) }.group_by(&:name)
        nodes.grep(Prism::LocalVariableReadNode).each do |read|
          next unless read.depth.zero?
          candidates = writes.fetch(read.name, [])
          next unless candidates.one? && candidates.first.is_a?(Prism::LocalVariableWriteNode)
          write = candidates.first
          next unless write.depth.zero? && dominates?(write, read)
          @values[read] = write.value
        end
      end
      super
    end

    def substitute?(expr) = @values.key?(expr)

    def edge(target, kind, key, expr, requires = [])
      if substitute?(expr)
        @replaced << [target, kind, @values[expr].type]
        return edge(target, kind, key, @values.fetch(expr), requires + [:binding_identity, :no_hidden_write])
      end
      super
    end
  end
end

if $PROGRAM_NAME == __FILE__
  root, project = ARGV
  tree = Prism.parse(Input.read(root)).value
  reference = inventory(project)
  before, after = [Chain::Source, Chain::Locals].map do |klass|
    scan = klass.new.initialize_mode([:branch, :short_circuit])
    scan.scan(tree)
    scan.build
    scan
  end
  old = before.graph.close
  current = after.graph.close
  raise "Changed baseline" unless old.all? { |k, v| current[k] == v }
  fresh = current.except(*old.keys)
  targets = after.replaced.map(&:first).uniq
  checks = fresh.map do |id, answer|
    status, type = reference[id]
    next :unchecked unless status == :typed && Chain::Graph.exact?(type)
    next :narrower_boolean if type == "bool" && %w[true false].include?(answer.type)
    answer.type == type ? :agree : :different
  end
  seeds = reference.filter_map do |id, (status, type, _)|
    [id, type] if status == :typed && Chain::Graph.exact?(type) &&
                  before.graph.rows.key?(id) && after.graph.rows.key?(id) &&
                  !old.key?(id) && !current.key?(id)
  end.to_h
  impacts = seeds.map do |id, type|
    single = {id => type}
    prior = before.graph.close(single, base: old)
    changed = after.graph.close(single, base: current)
    changed.keys - prior.keys - current.keys
  end
  p tried: seeds.size, new_effects: impacts.map(&:size).tally, unique: impacts.flatten.uniq.size
  p substitutions: after.replaced.size, targets: targets.size, fresh: fresh.size,
    downstream: (fresh.keys - targets).size, checks: checks.tally,
    stopped: targets.flat_map { after.graph.barriers(_1, current) }.tally,
    structural: [before, after].map { Chain::Minimum.new(_1.graph).forced.size }
end
