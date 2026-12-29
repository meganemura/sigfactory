# frozen_string_literal: true

require_relative "context"

module Chain
  class Tails < Context
    # Record the outermost boundary between a mention and the result.
    def roles(node, key, eligible, found, role = nil)
      return unless node
      id = case node
           when Prism::LocalVariableReadNode
             param = parameter_id(key, node.name)
             param if parameters.fetch(key, []).include?(param)
           when Prism::InstanceVariableReadNode
             field(key, node.name) unless key[1]
           when Prism::CallNode
             dest = origin(node, key)
             method_id(dest) if dest && defs.key?(dest) && dest.last != "initialize"
           end
      if eligible.include?(id)
        tag = role || (node.is_a?(Prism::CallNode) ? :local_result : :value)
        found << tag
      end
      node.compact_child_nodes.each do |part|
        boundary = role || case node
        when Prism::StatementsNode
          :discard unless node.body.last.equal?(part)
        when Prism::IfNode, Prism::UnlessNode
          :guard if node.predicate.equal?(part)
        when Prism::ElseNode, Prism::ParenthesesNode, Prism::AndNode, Prism::OrNode,
             Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode
          nil
        when Prism::CallNode
          if node.receiver.equal?(part)
            :receiver
          elsif node.arguments.equal?(part)
            node.attribute_write? ? :assignment : :argument
          else
            :block
          end
        when Prism::ArrayNode, Prism::HashNode, Prism::InterpolatedStringNode
          :construction
        else :unsupported
        end
        roles(part, key, eligible, found, boundary)
      end
    end

    def classify
      problem = Minimum.new(graph)
      remaining = problem.inputs.keys.to_set - problem.close([])
      refs = mentions(:tail)
      grouped = {}
      defs.each do |key, nodes|
        target = method_id(key)
        next unless remaining.include?(target) && nodes.one?
        prior = problem.inputs.fetch(target).any? { |k| k != target && remaining.include?(k) }
        next if prior
        eligible = (refs.fetch(target, Set.new) & remaining) - [target]
        next if eligible.empty?
        body = nodes.first.body
        tail = body.is_a?(Prism::StatementsNode) ? body.body.last : body
        found = Set.new
        roles(tail, key, eligible, found)
        raise "Missing mention" if found.empty?
        grouped[target] = [found, graph.rows.fetch(target).filter_map(&:stop).uniq, tail.type]
      end
      grouped
    end
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each do |root|
    scan = Chain::Tails.new.initialize_mode([:branch, :short_circuit])
    scan.scan(Prism.parse(Input.read(root)).value)
    scan.build
    groups = scan.classify.values
    p total: groups.size, exclusive: groups.map { _1.first.one? ? _1.first.first : :mixed }.tally,
      any: groups.flat_map { _1.first.to_a }.tally,
      direct: groups.select { _1.first.intersect?(Set[:value, :local_result]) }.flat_map { _1[1] }.tally
  end
end
