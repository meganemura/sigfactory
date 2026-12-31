# frozen_string_literal: true

require_relative "destination_obligations"

module Chain
  # A callee's return value is bounded by its callers' return types only
  # when every observed call returns the result directly and no symbol
  # reference, dynamic send, or unobserved call can invoke the callee.
  class ReturnedCalls < DestinationObligations
    def prepare(tree,lines)
      super
      @tree = tree
      @symbols = ResponseRoute.nodes(tree).grep(Prism::SymbolNode).map(&:unescaped).to_set
      @def_of = {}.compare_by_identity
      @key_of_def = {}.compare_by_identity
      defs.each do |key,bodies|
        bodies.each do |body|
          @key_of_def[body] = key
          ResponseRoute.nodes(body).each { |n| @def_of[n] = body }
        end
      end
      @calls_by_name = Hash.new { |h,k| h[k]=[] }
      ResponseRoute.nodes(tree).grep(Prism::CallNode).each do |call|
        @calls_by_name[call.name.to_s] << call
      end
      self
    end

    def local?(node)
      Prism::LocalVariableReadNode===node && node.depth.zero?
    end

    def clean_exit?(node,body,parents)
      while (node = parents[node])
        return true if node.equal?(body)
        return false if %i[begin_node ensure_node rescue_node rescue_modifier_node def_node
          block_node lambda_node class_node module_node singleton_class_node].include?(node.type)
      end
      false
    end

    def preserved_call?(body,site)
      parents = {}.compare_by_identity
      ResponseRoute.nodes(body).each do |n|
        n.compact_child_nodes.each { |child| parents[child] = n }
      end
      # A captured local can change independently of this suffix.
      return false if parents.keys.any? { |n| n.respond_to?(:depth) && n.depth.positive? &&
        n.type.to_s.start_with?("local_variable") }
      aliases = Set.new
      current = site
      while (parent = parents[current])
        case parent
        when Prism::DefNode
          return parent.equal?(body) && current.equal?(body.body)
        when Prism::StatementsNode
          index = parent.body.index { |n| n.equal?(current) }
          parent.body.drop(index+1).each do |n|
            case n
            when Prism::LocalVariableWriteNode
              return false unless n.depth.zero? && local?(n.value) && aliases.include?(n.value.name)
              aliases << n.name
            when Prism::LocalVariableReadNode
              return false unless local?(n) && aliases.include?(n.name)
            when Prism::ReturnNode
              args = n.arguments&.arguments
              return false unless args && args.one? && local?(args.first) && aliases.include?(args.first.name)
              return clean_exit?(n,body,parents)
            else return false
            end
          end
        when Prism::LocalVariableWriteNode
          return false unless parent.depth.zero? && parent.value.equal?(current)
          aliases << parent.name
        when Prism::ArgumentsNode
          ret = parents[parent]
          return false unless Prism::ReturnNode===ret && parent.arguments.one?
          return clean_exit?(ret,body,parents)
        when Prism::IfNode,Prism::UnlessNode
          return false if parent.predicate.equal?(current)
        when Prism::WhenNode
          return false unless parent.statements.equal?(current)
        when Prism::CaseNode
          return false if parent.predicate.equal?(current)
        when Prism::AndNode,Prism::OrNode
          return false unless parent.right.equal?(current)
        when Prism::BeginNode
          return false if parent.ensure_clause || parent.rescue_clause || parent.else_clause
        when Prism::ParenthesesNode,Prism::ElseNode
          # Transparent.
        else return false
        end
        current = parent
      end
      false
    end

    def classify(id,model)
      key = @keys[id]
      return :identity unless key && defs[key]&.one?
      name = key.last
      return :constructor if name=="initialize"
      return :definition unless active?(key)
      return :symbol_ref if @symbols.include?(name)
      sites = @calls_by_name[name]
      return :no_caller if sites.empty?
      callers = []
      sites.each do |call|
        return :shape if call.safe_navigation? || call.attribute_write? || call.block
        body = @def_of[call]
        return :outside_def unless body
        caller_key = @key_of_def[body]
        return :caller_inactive unless active?(caller_key)
        caller_id = method_id(caller_key)
        return :self_recursive if caller_id==id
        return :caller_untracked if model.missing.include?(caller_id) ||
          !(model.seeds.key?(caller_id) || model.targets.include?(caller_id))
        return :not_preserved unless preserved_call?(body,call)
        callers << caller_id
      end
      callers.uniq
    end

    def apply(model)
      @audit = {}
      graph = Graph.new
      graph.rows.merge!(model.graph.rows)
      prices = model.prices.dup
      model.targets.grep(/^m:/).each do |id|
        next if model.missing.include?(id) || !model.requirements.fetch(id).empty?
        result = audit[id] = classify(id,model)
        next unless Array===result
        # Retain a review of closed callers and caller return premises.
        gate = "review:returned_call:"+id
        prices[gate] = :review
        graph.add(gate,:review,stop: :outside)
        graph.rows[id] = graph.rows.fetch(id,[]).select { |e| e.kind==:gate }
        graph.add(id,:gate,source:gate)
        result.each do |caller_id|
          graph.add(id,:returned_call,source:caller_id,
            requires:%i[returned_call fixed_definitions body_identity closed_callers])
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
