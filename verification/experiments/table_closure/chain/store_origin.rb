# frozen_string_literal: true

require_relative "store_budget"
require_relative "relation"

module Chain
  class StoreOrigin < StoreBudget
    def find_type(node, modules)
      return unless node.is_a?(Prism::CallNode) && !node.safe_navigation? && !node.block
      if node.name == :first && !node.arguments && node.receiver.is_a?(Prism::CallNode) && node.receiver.name == :where
        tag = Relation.new(modules).route(node.receiver)
        return [:first, tag] if tag.is_a?(String)
      end
      return unless node.name == :find_by && node.arguments&.arguments&.one?
      arg = node.arguments.arguments.first
      return unless arg.is_a?(Prism::KeywordHashNode) && arg.elements.all? { _1.is_a?(Prism::AssocNode) }
      return unless node.receiver.is_a?(Prism::ConstantReadNode) || node.receiver.is_a?(Prism::ConstantPathNode)
      name = node.receiver.slice.delete_prefix("::")
      return unless name.match?(/\A[A-Z]\w*(?:::[A-Z]\w*)*\z/)
      return unless modules.dig(name, "objects")&.include?("ActiveRecord::Base")
      chain = modules.dig(name, "itself") || []
      lookup = Relation.new(modules)
      core = "ActiveRecord::Core::ClassMethods"
      return unless chain.include?(core) && lookup.lookup(chain, "find_by") == core
      return unless lookup.lookup(chain.drop(chain.index(core) + 1), "find_by") == "ActiveRecord::Querying"
      rel = modules.dig("#{name}::ActiveRecord_Relation", "objects")
      return unless rel&.include?("ActiveRecord::Relation") && lookup.lookup(rel, "find_by") == "ActiveRecord::FinderMethods"
      [:find, "::#{name} | nil"]
    end

    def origin_of(expr, method, nodes, modules)
      return find_type(expr, modules) unless expr.is_a?(Prism::LocalVariableReadNode) && expr.depth.zero?
      return if method.parameters
      return if nodes.any? { _1.is_a?(Prism::CallNode) && %i[eval binding local_variable_set].include?(_1.name) }
      writes = nodes.select { _1.class.name.match?(/LocalVariable.*(?:Write|Target)Node/) && _1.name == expr.name }
      return unless writes.one? && writes.first.is_a?(Prism::LocalVariableWriteNode) && writes.first.depth.zero?
      result = find_type(writes.first.value, modules)
      [:"local_#{result.first}", result.last] if result
    end

    def origins(modules, writers)
      sources = Hash.new { |h, k| h[k] = [] }
      defs.each do |key, bodies|
        next unless bodies.one? && !key[1]
        method = bodies.first
        nodes = ResponseRoute.nodes(method)
        nested = nodes.drop(1).any? { _1.is_a?(Prism::DefNode) || _1.is_a?(Prism::ClassNode) || _1.is_a?(Prism::ModuleNode) }
        nodes.grep(Prism::InstanceVariableWriteNode).each do |write|
          id = field(key, write.name)
          next unless writers.include?(id)
          sources[id] << (nested ? nil : origin_of(write.value, method, nodes, modules))
        end
      end
      sources.select do |id, values|
        graph.rows.fetch(id).none? { _1.stop == :complex_store } && values.size == graph.rows.fetch(id).size && values.none?(&:nil?) && values.map(&:last).uniq.one?
      end.transform_values(&:first)
    end

    def measure_origin(modules, reference)
      rows, = obligations(modules, {}, 0)
      writers = rows.flat_map { _1[1] }.map(&:last).uniq
      found = origins(modules, writers)
      counts = found.map { |id, (_, tag)| reference.dig(id, 1) == tag ? :agree : :other }.tally
      ready = rows.select do |_, needs, _, _|
        tags = needs.map { found.dig(_1.last, 1) }
        tags.none?(&:nil?) && tags.uniq.one?
      end
      { writers: writers.size, rules: found.values.map(&:first).tally, checks: counts,
        reads: ready.sum(&:first), fields: ready.map { _1[2] }.uniq.size }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  root, project = ARGV
  scan = Chain::StoreOrigin.new.initialize_mode([:branch, :short_circuit])
  scan.scan(Prism.parse(Input.read(root)).value)
  modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
  p scan.measure_origin(modules, inventory(project))
end
