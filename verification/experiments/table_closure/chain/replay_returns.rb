# frozen_string_literal: true

require_relative "replay_delta"
require_relative "source"

module Chain
  # Check the local signature intervention independently. Its argument
  # proof must survive even without a paid type, since buying the argument
  # later would replace that concrete type with an unknown variable.
  class ReplayReturns < Source
    def self.read(root)
      scan = new
      Dir.glob(File.join(root,"app/**/*.rb")).sort.each do |path|
        result = Prism.parse_file(path)
        raise "unread source" unless result.success?
        scan.scan(result.value)
      end
      scan
    end

    def apply(model,candidates,inputs,focused,dispatch: nil)
      graph = Graph.new
      graph.rows.merge!(model.graph.rows)
      prices = model.prices.dup
      known = model.replay([])
      defs.each do |key,bodies|
        id = method_id(key)
        next if key[1] || !candidates.key?(id) || bodies.size != 1
        next unless model.targets.include?(id) && model.requirements.fetch(id).empty?
        next unless candidates[id] == focused[id] && ProductBaseline.category(focused[id]) == :product
        body = bodies.first
        params = body.parameters
        next unless params && params.compact_child_nodes.one? && params.requireds.one?
        arg = params.requireds.first
        next unless Prism::RequiredParameterNode === arg
        param = parameter_id(key,arg.name)
        next unless inputs.key?(param) && known.key?(param)
        proof = known.fetch(param)
        next unless ReplayDelta.inputs(param=>proof)[param] == inputs[param]
        next unless proof.decisions.empty? && !proof.products.empty?
        calls = []
        reads = 0
        unsafe = body.body.nil? || body.body.breadth_first_search do |node|
          case node
          when Prism::CallNode
            calls << node
            %i[send __send__ public_send eval binding method_missing].include?(node.name)
          when Prism::LocalVariableReadNode
            reads += 1 if node.name == arg.name
            node.name != arg.name || !node.depth.zero?
          else
            !%i[statements_node if_node else_node unless_node and_node or_node
                true_node false_node nil_node self_node arguments_node
                constant_read_node constant_path_node return_node integer_node].include?(node.type)
          end
        end
        next if unsafe || calls.empty? || reads.zero?
        # Freeze the actual argument support, not a new purchasable
        # parameter edge. Carry all of its original product premises.
        graph.rows[id] = []
        graph.add(id,:rechecked,literal: focused.fetch(id)[1],
          requires: proof.assumptions.to_a | %i[product conditional_signature body_identity reviewed_dispatch])
        proof.products.each { |source| graph.add(id,:receiver_evidence,source: source) }
        calls.each do |call|
          if dispatch&.covered?(call,key.first,inputs.fetch(param))
            graph.rows[id].first.requires << :fixed_definitions unless graph.rows[id].first.requires.include?(:fixed_definitions)
            next
          end
          fee = "review:recheck:#{id}:#{call.location.start_offset}:#{call.location.end_offset}"
          prices[fee] = :review
          graph.add(fee,:review,stop: :outside)
          graph.add(id,:gate,source: fee)
        end
      end
      copy = model.dup
      copy.instance_variable_set(:@graph,graph)
      copy.instance_variable_set(:@prices,prices)
      copy.instance_variable_set(:@requirements,nil)
      copy
    end
  end
end
