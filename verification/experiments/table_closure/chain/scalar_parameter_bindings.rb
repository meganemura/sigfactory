# frozen_string_literal: true

require_relative "destination_obligations"

module Chain
  # Bind scalar optional, keyword, or block-sibling parameters that stopped at
  # :parameter_shape when every observed call matches nominal_bindings, no
  # symbol reference can invoke the method dynamically, and every bound actual
  # or default expression resolves to a literal, self, or tracked slot.
  class ScalarParameterBindings < DestinationObligations
    SCALAR = %i[required_parameter_node optional_parameter_node
      required_keyword_parameter_node optional_keyword_parameter_node].freeze

    def prepare(tree,lines)
      super
      @symbols = ResponseRoute.nodes(tree).grep(Prism::SymbolNode).map(&:unescaped).to_set
      @def_of = {}.compare_by_identity
      @key_of_def = {}.compare_by_identity
      @param_index = Hash.new { |h,k| h[k]=[] }
      defs.each do |key,bodies|
        bodies.each do |body|
          @key_of_def[body] = key
          ResponseRoute.nodes(body).each { |n| @def_of[n] = body }
          body.parameters&.compact_child_nodes&.each do |p|
            next unless p.respond_to?(:name) && p.name
            @param_index[parameter_id(key,p.name)] << [key,body,p]
          end
        end
      end
      @calls_by_name = Hash.new { |h,k| h[k]=[] }
      ResponseRoute.nodes(tree).grep(Prism::CallNode).each do |call|
        @calls_by_name[call.name.to_s] << call
      end
      self
    end

    def resolve_expr(node,ck,model)
      if LITERALS.key?(node.type)
        return [:literal,LITERALS.fetch(node.type)]
      end
      return unless ck
      case node
      when Prism::SelfNode
        [:literal,ck[1] ? "singleton(#{ck.first})" : ck.first]
      when Prism::InstanceVariableReadNode
        src = "v:#{ck.first}#{node.name}"
        [:source,src] if !model.missing.include?(src) && (model.seeds.key?(src) || model.targets.include?(src))
      when Prism::LocalVariableReadNode
        src = parameter_id(ck,node.name)
        [:source,src] if !model.missing.include?(src) && (model.seeds.key?(src) || model.targets.include?(src))
      when Prism::CallNode
        return if node.receiver || node.block || node.safe_navigation? || node.attribute_write?
        src = method_id([ck.first,ck[1],node.name.to_s])
        [:source,src] if !model.missing.include?(src) && (model.seeds.key?(src) || model.targets.include?(src))
      end
    end

    def classify(id,model)
      entries = @param_index[id]
      return :identity unless entries.one?
      key,body,param = entries.first
      return :non_scalar unless SCALAR.include?(param.type)
      return :definition unless active?(key)
      name = key.last
      return :symbol_ref if @symbols.include?(name)
      sites = name=="initialize" ? @calls_by_name["new"] : @calls_by_name[name]
      return :no_call if sites.empty?
      terms = []
      sites.each do |call|
        bound = nominal_bindings(body.parameters,call)
        return :unmatched_call unless Hash===bound
        caller_body = @def_of[call]
        ck = caller_body ? @key_of_def[caller_body] : nil
        val = bound[param.name]
        if val==:default || (Array===val && val.first==:default)
          return :missing_default unless param.respond_to?(:value) && param.value
          term = resolve_expr(param.value,key,model)
          return :unresolvable_expr unless term
          terms << term
        elsif Array===val
          nodes = val.grep(Prism::Node)
          return :empty_binding if nodes.empty?
          nodes.each do |v|
            term = resolve_expr(v,ck,model)
            return :unresolvable_expr unless term
            terms << term
          end
        elsif Prism::Node===val
          term = resolve_expr(val,ck,model)
          return :unresolvable_expr unless term
          terms << term
        else
          return :empty_binding
        end
      end
      terms.uniq
    end

    def apply(model,stops:%i[parameter_shape])
      @audit = {}
      graph = Graph.new
      graph.rows.merge!(model.graph.rows)
      prices = model.prices.dup
      model.targets.grep(/^p:/).each do |id|
        next if model.missing.include?(id) || !model.requirements.fetch(id).empty?
        next unless stops.include?(model.graph.rows[id]&.first&.stop)
        result = audit[id] = classify(id,model)
        next unless Array===result
        gate = "review:scalar_param:"+id
        prices[gate] = :review
        graph.add(gate,:review,stop: :outside)
        graph.rows[id] = graph.rows.fetch(id,[]).select { |e| e.kind==:gate }
        graph.add(id,:gate,source:gate)
        result.each do |kind,val|
          if kind==:literal
            graph.add(id,:scalar_param,literal:val,
              requires:%i[scalar_param fixed_definitions body_identity closed_callers])
          else
            graph.add(id,:scalar_param,source:val,
              requires:%i[scalar_param fixed_definitions body_identity closed_callers])
          end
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
