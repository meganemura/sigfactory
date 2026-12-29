# frozen_string_literal: true

require_relative "query_cross"

module Chain
  class QueryCardinality < QueryCross
    def self.parameter?(node)
      if node.is_a?(Prism::OrNode)
        return parameter?(node.left) && parameter?(node.right)
      end
      return false unless node.is_a?(Prism::CallNode) && node.name == :[] && !node.block
      base = node.receiver
      base.is_a?(Prism::CallNode) && base.name == :params && !base.receiver &&
        !base.arguments && !base.block && node.arguments&.arguments&.one? &&
        node.arguments.arguments.first.is_a?(Prism::SymbolNode)
    end

    def self.shape(node)
      return :other unless node.is_a?(Prism::CallNode) && node.receiver && !node.block
      return :predicate if %i[find_by find_by!].include?(node.name)
      return :creation if node.name == :create!
      return :other unless node.name == :find
      args = node.arguments&.arguments
      return :multiple_or_dynamic unless args&.one?
      arg = args.first
      return :parameter if parameter?(arg)
      return :array if arg.is_a?(Prism::ArrayNode)
      return :scalar if arg.is_a?(Prism::StringNode) || arg.is_a?(Prism::IntegerNode)
      :unknown
    end

    def cardinality(modules, reference)
      selected = []
      cross(modules, reference) do |_, writers, state|
        next unless state == :unresolved && !writers.empty?
        next unless writers.all? { |id| graph.rows.fetch(id).all? { _1.stop == :receiver } }
        selected << writers
      end
      writes = Hash.new { |h, k| h[k] = [] }
      defs.each do |key, bodies|
        next if key[1] || !bodies.one?
        ResponseRoute.nodes(bodies.first).grep(Prism::InstanceVariableWriteNode).each do |node|
          writes[field(key, node.name)] << QueryCardinality.shape(node.value)
        end
      end
      groups = selected.map { |ids| ids.flat_map { writes.fetch(_1) } }
      { fields: groups.size, writes: groups.flatten.tally,
        parameter_fields: groups.count { _1.include?(:parameter) },
        parameter_only: groups.count { _1.uniq == [:parameter] },
        all_find: writes.values.flatten.count { %i[parameter multiple_or_dynamic array scalar unknown].include?(_1) },
        all_parameter: writes.values.flatten.count(:parameter) }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each_slice(2) do |root, project|
    scan = Chain::QueryCardinality.new.initialize_mode([:branch, :short_circuit])
    scan.scan(Prism.parse(Input.read(root)).value)
    modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
    p scan.cardinality(modules, inventory(project))
  end
end
