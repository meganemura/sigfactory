# frozen_string_literal: true

require_relative "intermediate_calls"

module Chain
  class DeferredActuals < IntermediateCalls
    Slot = Data.define(:source)
    attr_reader :deferred, :installed

    attr_reader :module_checks

    # Do not seed module self. Transport only concrete receivers of
    # verified incoming calls under the existing all-calls premise.
    def implicit_receivers(id)
      owner,side,message = @key
      return super if @modules.dig(owner.delete_prefix("::"),"class")
      checks = (@module_checks ||= {})
      checks[id] = :definition
      throw :unknown unless !side && @modules.dig(owner.delete_prefix("::"),"class") == false &&
        defs.fetch(@key,[]).one? && message != "initialize"
      checks[id] = :absent
      calls = @sites.fetch(message.to_sym,[])
      throw :unknown if calls.empty? || !@parent_sites.fetch(@key,[]).empty?
      types = Set.new
      calls.each do |site|
        checks[id] = :caller
        context = @contexts[site]
        throw :unknown unless context && !@reflectors.key?(site) && !site.block &&
          !site.safe_navigation? && !site.attribute_write?
        recv = site.receiver
        throw :unknown unless Prism::CallNode === recv && recv.name == :new
        type = seed(recv,context.first)
        throw :unknown unless type
        checks[id] = :route
        dest, = indexed_target(type,site,@locations)
        throw :unknown unless dest == @key
        types << type
      end
      checks[id] = :verified
      @needs.merge(%i[all_calls fixed_definitions body_identity])
      types
    end

    attr_reader :extra_contexts

    # Defaults and method-level rescue/ensure keep lexical self, but
    # local assignments may not dominate the call. Use the restricted
    # argument path, which requires independent actual expressions.
    def index_calls(tree)
      super
      @extra_contexts = {}
      defs.each do |key,ds|
        next unless ds.one?
        d = ds.first
        roots = [d.parameters]
        roots << d.body if Prism::BeginNode === d.body
        next if ResponseRoute.nodes(d).grep(Prism::CallNode).any? do |c|
          %i[eval binding local_variable_set].include?(c.name)
        end
        roots.compact.each do |root|
          queue = [root]
          queue.each do |node|
            next if %i[block_node lambda_node def_node class_node module_node singleton_class_node].include?(node.type)
            queue.concat(node.compact_child_nodes)
            next unless Prism::CallNode === node && !@contexts.key?(node) && !@block_contexts.key?(node)
            next unless !node.receiver || Prism::SelfNode === node.receiver || independent_expression?(node.receiver)
            @block_contexts[node] = [key,Set.new,{}]
            @extra_contexts[node.location.start_offset] = root.type
          end
        end
      end
    end

    attr_reader :actual_branches

    def branch_values(expr)
      context = [@key,@written,@locals,@rebound]
      span = [expr.location.start_offset,expr.location.end_offset]
      (@actual_branches ||= {})[span] = :unknown
      throw :unknown if ResponseRoute.nodes(expr).any? do |n|
        %i[return_node break_node next_node redo_node retry_node rescue_node ensure_node
          block_node lambda_node].include?(n.type)
      end
      inputs = Set.new
      alternatives(expr).each do |arm|
        @key,@written,@locals,@rebound = context
        values = arm ? actual_values(arm) : Set["nil"]
        throw :unknown if values.empty? || values.include?(:erased_container)
        inputs.merge(values)
      end
      throw :unknown unless inputs.any? { |v| Slot === v }
      @needs.merge(%i[ordinary_control exit_coverage])
      @actual_branches[span] = :complete
      inputs
    ensure
      @key,@written,@locals,@rebound = context
    end

    attr_reader :field_transfers, :pending_actuals

    def field_input(expr)
      id = field(@key,expr.name)
      checks = (@field_transfers ||= {})
      checks[id] = :context
      throw :unknown if @key[1] || @key.last == "initialize" || @dynamic.include?(@key.first)
      checks[id] = :store
      init = @initial_fields[id]
      throw :unknown unless init && init.first.first == @key.first
      @needs.merge(%i[after_initialization all_stores field_identity])
      checks[id] = :verified
      Set[Slot.new(id)]
    end

    def actual_values(expr)
      needs,signatures = @needs.dup,@signatures.dup
      values = catch(:unknown) { super }
      return values if values
      @needs,@signatures = needs,signatures
      while Prism::LocalVariableReadNode === expr
        throw :unknown unless expr.depth.zero?
        write = @locals[expr.name]
        unless write
          throw :unknown if @written.include?(expr.name)
          ds = defs.fetch(@key,[])
          throw :unknown unless ds.one? && ds.first.parameters&.compact_child_nodes&.any? do |p|
            %i[required_parameter_node optional_parameter_node required_keyword_parameter_node
              optional_keyword_parameter_node].include?(p.type) && p.name == expr.name
          end
          return Set[Slot.new(parameter_id(@key,expr.name))]
        end
        throw :unknown unless write.location.end_offset <= expr.location.start_offset
        expr = write.value
      end
      (@pending_actuals ||= {})[[expr.location.start_offset,expr.location.end_offset]] = expr.type
      return field_input(expr) if Prism::InstanceVariableReadNode === expr
      return branch_values(expr) if Prism::IfNode === expr || Prism::UnlessNode === expr ||
        Prism::CaseNode === expr || Prism::ParenthesesNode === expr
      throw :unknown unless Prism::CallNode === expr && @contexts.key?(expr) &&
        !expr.block && !expr.safe_navigation? && !expr.attribute_write? &&
        !%i[method_missing send public_send __send__ eval initialize].include?(expr.name)
      dest, = expr.receiver ? context_target(expr,@locations) : resolve(expr,@key,@locations)
      throw :unknown unless dest
      Set[Slot.new(method_id(dest))]
    end

    # Keep slots out of the concrete fixed point. Only a complete batch
    # can supply edges. Every distinct source must subsequently close.
    attr_reader :mixed_receivers

    def receiver_only_argument?(id,values)
      if values.include?(:erased_container)
        names = values - [:erased_container]
        return super if names.subset?(Set["::Array","::Hash"])
        return true unless names.all? do |t|
          String === t && (%w[::Array ::Hash true false bool nil].include?(t) ||
            (Graph.exact?(t) && @modules.dig(t.delete_prefix("::"),"class")))
        end
        (@mixed_receivers ||= Set.new) << id
        (@container_parameters ||= {})[id] = [names,@needs.dup,@signatures.dup]
        return true
      end
      return super unless values.any? { |v| Slot === v }
      slots,types = values.partition { |v| Slot === v }
      sources = slots.map(&:source)
      if !sources.include?(id) && types.all? { |t| String === t && Graph.exact?(t) }
        @deferred[id] = [sources,types,@needs.to_a,@signatures.dup]
      end
      true
    end

    attr_reader :exception_exits

    def exits(d,key,rbs = nil)
      return super unless @iterating && Prism::BeginNode === d.body
      body = d.body
      checks = (@exception_exits ||= {})
      checks[key] = :control
      nodes = ResponseRoute.nodes(d)
      return if nodes.any? do |n|
        (n != d && %i[def_node class_node module_node singleton_class_node lambda_node
          block_node ensure_node retry_node break_node redo_node].include?(n.type)) ||
          (Prism::CallNode === n && %i[binding eval local_variable_set instance_variable_set].include?(n.name))
      end
      # A rescue arm can be reached before any body assignment completes.
      @key,@rbs,@locals,@rebound = key,rbs,{},Set.new
      @written = nodes.filter_map { |n| n.name if n.type.to_s.match?(/local_variable_.*(write|target)/) }.to_set
      @needs = Set[:ordinary_control,:body_identity,:exit_coverage]
      @signatures = []
      paths = nodes.grep(Prism::ReturnNode)
      paths << (body.else_clause ? body.else_clause.statements : body.statements)
      arm = body.rescue_clause
      while arm
        paths << arm.statements
        arm = arm.subsequent
      end
      checks[key] = :unknown
      catch(:unknown) do
        types = paths.reduce(Set.new) do |all,path|
          values = evaluate(path)
          throw :unknown if values.empty?
          all | values
        end
        checks[key] = :other
        throw :unknown unless types.subset?(Set["true","false","bool"])
        join = Graph.new
        types.each { |type| join.add("exit",:return,literal: type,requires: @needs.to_a) }
        result = join.answer("exit",{})
        throw :unknown unless result
        checks[key] = :resolved
        Set[result.type]
      end
    end

    attr_reader :boolean_inputs

    def argument_batch(graph,tree,rbs)
      @initial_fields ||= initializer_writes(graph)
      @boolean_inputs ||= Set.new
      # Receiver-only discoveries do not grow the concrete fact table.
      # Revisit earlier callers until the set of eligible formals stabilizes.
      batch = nil
      loop do
        count = @container_parameters.to_h.size
        @deferred = {}
        batch = super
        break if @container_parameters.to_h.size == count
      end
      batch.each do |id,(values,needs,sigs)|
        next unless id.start_with?("p:") && needs.include?(:all_calls) && values.size > 1
        next unless values.all? { |t| %w[true false bool].include?(t) }
        edges = graph.rows.fetch(id,[])
        next unless edges.all? { |e| e.kind == :pass && !e.message && !e.requires.include?(:free_result) }
        join = Graph.new
        values.each { |t| join.add(id,:pass,literal: t,requires: needs) }
        next unless join.answer(id,{})&.type == "bool"
        @boolean_inputs << id
        values.replace(["bool"])
        needs.replace(needs | edges.flat_map(&:requires))
      end
    end

    def apply(...)
      graph,*rest = super
      @installed = Set.new
      @deferred.each do |id,(sources,types,needs,sigs)|
        edges = graph.rows.fetch(id,[])
        next unless sources.all? { |source| graph.rows.key?(source) } && !facts.key?(id) && revisit_parameter?(edges)
        next unless edges.any?(&:stop) && edges.all? do |e|
          e.kind == :pass && !e.message && (!e.source || sources.include?(e.source)) &&
            (!e.literal || types.include?(e.literal)) && !e.requires.include?(:free_result)
        end
        requires = needs | edges.flat_map(&:requires)
        graph.rows[id] = sources.map { |source| Edge.new(:pass,source,nil,nil,requires,nil) } +
          types.map { |type| Edge.new(:pass,nil,type,nil,requires,nil) }
        contracts[id] = sigs unless sigs.empty?
        @installed << id
      end
      [graph,*rest]
    end
  end
end
