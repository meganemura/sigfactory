# frozen_string_literal: true

require_relative "relation_find"

module Chain
  class QueryReturn < RelationFind
    def tails(modules)
      defs.each_with_object({}) do |(key, bodies), result|
        next unless bodies.one? && bodies.first.body.is_a?(Prism::StatementsNode)
        method = bodies.first
        tail = method.body.body.last
        nodes = ResponseRoute.nodes(method)
        next if nodes.drop(1).any? { %i[def_node class_node module_node return_node block_node lambda_node].include?(_1.type) }
        if tail.is_a?(Prism::LocalVariableReadNode)
          next unless method.body.body.any? { _1.is_a?(Prism::LocalVariableWriteNode) && _1.name == tail.name }
        end
        origin = origin_of(tail, method, nodes, modules)
        result[method_id(key)] = origin if origin
      end
    end

    def measure_returns(modules, reference)
      found = tails(modules)
      { origins: found.values.map(&:first).tally,
        checks: found.map { |id, (_, tag)| reference.dig(id, 1) == tag ? :agree : reference.dig(id, 0) || :absent }.tally,
        followers: graph.rows.filter_map do |id, edges|
          next unless id.start_with?("v:") && edges.all? { _1.kind == :write && found.key?(_1.source) }
          tags = edges.map { found.fetch(_1.source).last }.uniq
          next unless tags.one?
          reference.dig(id, 1) == tags.first ? :agree : reference.dig(id, 0) || :absent
        end.tally }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  root, project = ARGV
  scan = Chain::QueryReturn.new.initialize_mode([:branch, :short_circuit])
  scan.scan(Prism.parse(Input.read(root)).value)
  scan.build
  modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
  p scan.measure_returns(modules, inventory(project))
end
