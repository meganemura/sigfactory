# frozen_string_literal: true

require_relative "expression_sites"

module Chain
  # Reaching definitions at each program point. Only demanded values
  # are evaluated later. nil environment means control did not continue.
  class ExitSlice
    attr_reader :values, :returns
    Param = Data.define(:name)
    NEST = %i[def_node class_node module_node singleton_class_node lambda_node].freeze
    UNSTRUCTURED = %i[retry_node redo_node next_node break_node while_node until_node for_node
      rescue_modifier_node].freeze

    def self.analyze(d)
      parts = ResponseRoute.nodes(d)
      return if parts.any? { |n| n != d && (NEST + UNSTRUCTURED).include?(n.type) }
      return if parts.grep(Prism::CallNode).any? { |c| Requirements::REFLECTION.include?(c.name) }
      return if parts.grep(Prism::BlockNode).any? { |b| ResponseRoute.nodes(b).any? { |n| n.type == :return_node } }
      catch(:unstructured) { new(d) }
    end

    def initialize(d)
      @values = {}.compare_by_identity
      @writes = ResponseRoute.nodes(d).select { |n| local_write?(n) }.group_by(&:name)
      @captured_writes = ResponseRoute.nodes(d).grep(Prism::BlockNode).flat_map do |b|
        ResponseRoute.nodes(b).filter_map { |n| n.name if local_write?(n) && n.depth.positive? }
      end.to_set
      @returns = Set.new
      @seen = Set.new
      env = {}
      if d.parameters
        d.parameters.compact_child_nodes.each do |p|
          throw :unstructured unless p.respond_to?(:name) && p.name
          throw :unstructured if env.key?(p.name)
          throw :unstructured if ResponseRoute.nodes(p).any? { |n| local_write?(n) }
          # A rest slot describes each element. The body reads a container.
          scalar = %i[required_parameter_node optional_parameter_node required_keyword_parameter_node optional_keyword_parameter_node]
          env[p.name] = scalar.include?(p.type) ? Set[Param.new(p.name)] : Set[:unknown]
        end
      end
      final,tail = flow(d.body,env)
      @returns.merge(tail) if final
      check_exits(d)
    end

    def check_exits(d)
      throw :unstructured unless ResponseRoute.nodes(d).grep(Prism::ReturnNode).to_set == @seen
    end

    def local_write?(node) = node.type.to_s.match?(/local_variable_.*(write|target)/)

    def join(results)
      live = results.select(&:first)
      return [nil,Set.new] if live.empty?
      keys = live.flat_map { |env,_| env.keys }.uniq
      env = keys.to_h do |k|
        [k,live.reduce(Set.new) { |s,(e,_)| s | e.fetch(k,Set[:nil]) }]
      end
      [env,live.reduce(Set.new) { |s,(_,v)| s | v }]
    end

    def flow(n,env)
      return [nil,Set.new] unless env
      return [env,Set[:nil]] unless n
      next_env,leaves = walk(n,env)
      values[n] = leaves
      [next_env,leaves]
    end

    # A block may run after its creating statement. Only reuse an
    # enclosing binding if no assignment could still change it. Never
    # equate a yielded value or an inner shadow with the enclosing slot.
    def capture(node,env,boundary,depth = 0)
      depth += 1 if Prism::BlockNode === node
      if Prism::LocalVariableReadNode === node
        safe = node.depth == depth && !@captured_writes.include?(node.name) &&
          @writes.fetch(node.name,[]).all? { |w| w.location.end_offset <= boundary }
        values[node] = safe ? env.fetch(node.name,Set[:unknown]) : Set[:unknown]
      elsif Prism::ItLocalVariableReadNode === node
        values[node] = Set[:unknown]
      end
      node.compact_child_nodes.each { |child| capture(child,env,boundary,depth) }
    end

    def walk(n,env)
      case n
      when Prism::StatementsNode
        n.body.reduce([env,Set[:nil]]) { |(e,_),child| flow(child,e) }
      when Prism::ParenthesesNode then flow(n.body,env)
      when Prism::ElseNode then flow(n.statements,env)
      when Prism::BeginNode
        body = flow(n.statements,env)
        alternatives = [n.else_clause ? flow(n.else_clause,body.first) : body]
        handler = n.rescue_clause
        if handler
          # An exception may see any prefix of the body or of the
          # exception matching expressions. Forget affected bindings.
          exceptional = env.dup
          ResponseRoute.nodes(n).each { |v| exceptional[v.name] = Set[:unknown] if local_write?(v) }
          while handler
            alternatives << flow(handler.statements,exceptional)
            handler = handler.subsequent
          end
        end
        merged,results = join(alternatives)
        if n.ensure_clause
          parts = ResponseRoute.nodes(n.ensure_clause)
          throw :unstructured if parts.any? { |v| v.type == :return_node }
          parts.each { |v| merged[v.name] = Set[:unknown] if merged && local_write?(v) }
        end
        [merged,results]
      when Prism::MultiWriteNode
        names = n.lefts + n.rights + [n.rest].compact
        throw :unstructured unless names.all? { |v| %i[local_variable_target_node instance_variable_target_node].include?(v.type) }
        after,value = flow(n.value,env)
        return [nil,Set.new] unless after
        state = after.dup
        exact = n.rights.empty? && !n.rest && Prism::ArrayNode === n.value &&
          n.value.elements.none? { |v| Prism::SplatNode === v }
        names.each_with_index do |v,i|
          leaf = exact ? (n.value.elements[i] ? values.fetch(n.value.elements[i],Set[:unknown]) : Set[:nil]) : Set[:unknown]
          values[v] = leaf
          state[v.name] = leaf if Prism::LocalVariableTargetNode === v
        end
        [state,value]
      when Prism::IfNode, Prism::UnlessNode
        before, = flow(n.predicate,env)
        other = Prism::IfNode === n ? n.subsequent : n.else_clause
        join([flow(n.statements,before),flow(other,before)])
      when Prism::CaseNode
        before, = n.predicate ? flow(n.predicate,env) : [env]
        alternatives = n.conditions.map do |arm|
          throw :unstructured if arm.conditions.any? { |c| ResponseRoute.nodes(c).any? { |p| local_write?(p) } }
          flow(arm.statements,before)
        end
        join(alternatives + [flow(n.else_clause,before)])
      when Prism::AndNode, Prism::OrNode
        left = flow(n.left,env)
        join([left,flow(n.right,left.first)])
      when Prism::ReturnNode
        args = n.arguments&.arguments || []
        throw :unstructured if args.size > 1 || Prism::SplatNode === args.first
        @seen << n
        _,v = flow(args.first,env)
        @returns.merge(v)
        [nil,Set.new]
      when Prism::LocalVariableReadNode
        known = n.depth.zero? && !@captured_writes.include?(n.name)
        [env,known ? env.fetch(n.name,Set[:nil]) : Set[:unknown]]
      when Prism::LocalVariableWriteNode
        throw :unstructured unless n.depth.zero?
        e,v = flow(n.value,env)
        [e&.merge(n.name=>v),v]
      when Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode
        throw :unstructured unless n.depth.zero?
        e,v = flow(n.value,env)
        join([[env,env.fetch(n.name,Set[:nil])],[e&.merge(n.name=>v),v]])
      when Prism::InstanceVariableWriteNode
        flow(n.value,env)
      when Prism::InstanceVariableOrWriteNode
        e,v = flow(n.value,env)
        join([[env,Set[n]],[e,v]])
      else
        throw :unstructured if local_write?(n)
        # Call arguments can consume locals, but never infer a write
        # order from raw child traversal or execute a block here.
        unless Prism::BlockNode === n
          n.compact_child_nodes.each do |child|
            if Prism::BlockNode === child
              capture(child,env,child.location.start_offset)
              next
            end
            throw :unstructured if ResponseRoute.nodes(child).any? { |p| local_write?(p) || p.type == :return_node }
            flow(child,env)
          end
        end
        [env,Set[n]]
      end
    end
  end
end
