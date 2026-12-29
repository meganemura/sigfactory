# frozen_string_literal: true

require_relative "context"

module Chain
  class Isolated < Context
    def isolated
      problem = Minimum.new(graph)
      remaining = problem.inputs.keys.to_set - problem.close([])
      linked = Set.new
      remaining.each do |target|
        problem.inputs.fetch(target).each do |source|
          next unless remaining.include?(source)
          linked << target << source
        end
      end
      remaining - linked
    end

    def inputs(slots)
      blockers = Hash.new(0)
      uses = Hash.new(0)
      defs.each do |key, bodies|
        next unless bodies.one?
        body = bodies.first
        reads = ResponseRoute.nodes(body).grep(Prism::LocalVariableReadNode).group_by(&:name)
        body.parameters&.compact_child_nodes&.each do |param|
          next unless param.respond_to?(:name) && param.name
          id = parameter_id(key, param.name)
          next unless slots.include?(id)
          blockers[param.type] += 1
          refs = reads.fetch(param.name, [])
          uses[refs.empty? ? :absent : (refs.any? { _1.depth.zero? } ? :direct : :nested)] += 1
        end
      end
      [blockers, uses]
    end

    def consumers(tree)
      slots = isolated
      methods = defs.keys.select { slots.include?(method_id(_1)) }
      all = ResponseRoute.nodes(tree)
      by_name = all.grep(Prism::CallNode).group_by { _1.name.to_s }
      parent = {}
      all.each { |node| node.compact_child_nodes.each { parent[_1.object_id] = node } }
      destinations = []
      sites = Hash.new { |h, k| h[k] = [] }
      defs.each do |context, nodes|
        nodes.each do |body|
          ResponseRoute.nodes(body).grep(Prism::CallNode).each do |call|
            dest = origin(call, context)
            next unless dest && slots.include?(method_id(dest))
            outer = parent[call.object_id]
            if outer.is_a?(Prism::ArgumentsNode)
              send = parent[outer.object_id]
              target = send.is_a?(Prism::CallNode) ? origin(send, context) : nil
              destinations << if !target
                                :unresolved
                              elsif !defs.key?(target)
                                :outside
                              elsif !parameters.key?(target)
                                :parameters
                              elsif send.block || send.safe_navigation? ||
                                    outer.arguments.size != parameters.fetch(target).size ||
                                    outer.arguments.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::KeywordHashNode) }
                                :shape
                              else
                                :other
                              end
            end
            role = case outer
                   when Prism::CallNode then :receiver
                   when Prism::ArgumentsNode then :argument
                   when Prism::StatementsNode then outer.body.last.equal?(call) ? :tail_statement : :discard
                   when Prism::IfNode, Prism::UnlessNode, Prism::OrNode, Prism::AndNode then :choice
                   when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode then :store
                   else :other
                   end
            sites[dest] << role
          end
        end
      end
      symbols = all.grep(Prism::SymbolNode).map(&:unescaped).to_set
      groups = methods.group_by do |key|
        if sites.key?(key)
          :lexical
        elsif by_name.key?(key.last)
          :name_only
        elsif symbols.include?(key.last)
          :symbol_only
        else
          :no_marker
        end
      end
      { inputs: inputs(slots), arguments: destinations.tally, isolated: slots.size, kinds: slots.map { _1[0] }.tally,
        methods: groups.transform_values(&:size), uses: sites.values.flatten.tally,
        unique_roles: sites.values.map { |roles| roles.uniq.one? ? roles.first : :mixed }.tally }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each do |root|
    tree = Prism.parse(Input.read(root)).value
    scan = Chain::Isolated.new.initialize_mode([:branch, :short_circuit])
    scan.scan(tree)
    scan.build
    p scan.consumers(tree)
  end
end
