# frozen_string_literal: true

require_relative "destination_obligations"

module Chain
  # A result bounds every incoming value only if the body is total and
  # every exit returns that binding. Filtering to normal paths is unsafe.
  class ReturnedInputs < DestinationObligations
    SCALAR = %i[required_parameter_node optional_parameter_node
      required_keyword_parameter_node optional_keyword_parameter_node].freeze
    PURE = %i[statements_node parentheses_node local_variable_read_node
      local_variable_write_node arguments_node return_node if_node unless_node
      else_node and_node or_node nil_node true_node false_node integer_node
      float_node string_node symbol_node self_node].freeze

    def classify(id,entries,model)
      return :identity unless entries.one?
      key,body,param = entries.first
      return :aggregate unless SCALAR.include?(param.type)
      return :constructor if key.last=="initialize"
      return :definition unless active?(key)
      args = body.parameters.compact_child_nodes
      return :binding unless args.all? { |p| SCALAR.include?(p.type) } &&
        args.map(&:name).uniq.size==args.size
      return :default unless args.all? { |p| !p.respond_to?(:value) ||
        LITERALS.key?(p.value.type) || Prism::LocalVariableReadNode===p.value }
      return :empty unless body.body
      nodes = ResponseRoute.nodes(body.body)
      return :effect unless nodes.all? { |n| PURE.include?(n.type) }
      return :rebound if nodes.any? { |n| Prism::LocalVariableWriteNode===n && n.name==param.name }
      flow = ExitSlice.analyze(body)
      return :control unless flow
      return :different unless flow.returns==Set[ExitSlice::Param.new(param.name)]
      source = method_id(key)
      return :result if model.missing.include?(source) ||
        !(model.seeds.key?(source) || model.targets.include?(source))
      [source]
    end

    def apply(model)
      @audit = {}
      index = Hash.new { |h,k| h[k]=[] }
      defs.each do |key,bodies|
        bodies.each do |body|
          body.parameters&.compact_child_nodes&.each do |p|
            next unless p.respond_to?(:name) && p.name
            index[parameter_id(key,p.name)] << [key,body,p]
          end
        end
      end
      graph = Graph.new
      graph.rows.merge!(model.graph.rows)
      prices = model.prices.dup
      model.targets.grep(/^p:/).each do |id|
        next if model.missing.include?(id) || !model.requirements.fetch(id).empty?
        result = audit[id] = classify(id,index[id],model)
        next unless Array===result
        # Retain a review of the result premise across all invocations.
        gate = "review:returned_input:"+id
        prices[gate] = :review
        graph.add(gate,:review,stop: :outside)
        graph.rows[id] = graph.rows.fetch(id,[]).select { |e| e.kind==:gate }
        graph.add(id,:gate,source:gate)
        graph.add(id,:returned_input,source:result.first,
          requires:%i[returned_input fixed_definitions body_identity total_exit])
      end
      copy = model.dup
      copy.instance_variable_set(:@graph,graph)
      copy.instance_variable_set(:@prices,prices)
      copy.instance_variable_set(:@requirements,nil)
      copy
    end
  end
end
