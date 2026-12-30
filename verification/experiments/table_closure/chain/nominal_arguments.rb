# frozen_string_literal: true

require_relative "nominal_shortcuts"

module Chain
  class NominalArguments < NominalShortcuts
    attr_reader :barriers, :receiver_shapes

    attr_reader :review_routes, :rootless_checks

    def review_lookup(root,message)
      types = facts[root]
      return :unknown unless types && !types.empty?
      routes = types.map do |type|
        name = {"nil"=>"NilClass","true"=>"TrueClass","false"=>"FalseClass"}.fetch(type,type.delete_prefix("::"))
        _,_,info = lookup(name,false,message)
        next :native if info == 0
        next :missing unless Array === info
        info.first.to_s.start_with?("/runbox/app/app/") ? :application : :other_ruby
      end
      routes.uniq.one? ? routes.first : :mixed
    end

    def reviewed_target(call,path,key,locations)
      return if call.block || call.attribute_write? || call.safe_navigation? ||
        %i[method_missing send public_send __send__ eval].include?(call.name)
      recv = call.receiver
      root = path.source
      return unless facts[root]&.one?
      case recv
      when Prism::CallNode
        return if Prism::LocalVariableReadNode === recv.receiver
        dest, = resolve(recv,key,locations)
        return unless dest && method_id(dest) == root
      when Prism::InstanceVariableReadNode
        return if key[1] || @dynamic.include?(key.first) || field(key,recv.name) != root
        @needs.merge(%i[after_initialization all_stores field_identity])
      else
        return
      end
      @needs.merge(@premises.fetch(root,[]))
      indexed_target(facts[root].first,call,locations)
    end

    def context_target(call,locations)
      return unless call.receiver && !call.block && !call.safe_navigation? && !call.attribute_write?
      return if %i[method_missing send public_send __send__ eval initialize].include?(call.name)
      @key,@written,@locals = @contexts.fetch(call)
      @rebound = @written
      types = catch(:unknown) { receiver_values(call.receiver) }
      return unless types && !types.empty?
      routes = types.map { |type| indexed_target(type,call,locations) }
      return unless routes.all? && routes.map(&:first).uniq.one?
      routes.first
    end

    def reviewed_exit(d)
      body = d.body
      return unless Prism::StatementsNode === body
      nodes = ResponseRoute.nodes(d)
      return if nodes.any? { |n| %i[return_node block_node lambda_node rescue_node ensure_node].include?(n.type) }
      expr = body.body.last
      if Prism::LocalVariableReadNode === expr
        writes = nodes.select { |n| n.type.to_s.match?(/local_variable_.*(write|target)/) }.group_by(&:name)
        locals = dominating_locals(body,writes)
        while Prism::LocalVariableReadNode === expr
          write = locals[expr.name]
          return unless expr.depth.zero? && write && write.location.end_offset <= expr.location.start_offset
          expr = write.value
        end
      end
      expr if Prism::CallNode === expr && @contexts.key?(expr)
    end

    def apply(row,tree,locations,rbs)
      graph,*rest = super
      @review_routes = {}
      @rootless_checks = {}
      copy = Graph.new
      copy.rows.merge!(graph.rows)
      defs.each do |key,ds|
        next unless ds.one? && key.last != "initialize"
        id = method_id(key)
        edges = graph.rows.fetch(id,[])
        gates,paths = edges.partition { |e| e.kind == :gate }
        next unless paths.one? && !gates.empty?
        next unless gates.each_with_index.all? { |g,i| g.source == "review:" + JSON.generate([id,0,i]) }
        path = paths.first
        next unless path.kind == :return
        rootless = path.stop == :receiver && !path.source && !path.message
        next unless rootless || path.requires.include?(:free_result)
        @rootless_checks[id] = :exit if rootless
        call = reviewed_exit(ds.first)
        next unless call
        @needs = Set.new
        @signatures = []
        @rbs = rbs
        @rebound = @contexts.fetch(call)[1]
        if rootless
          @rootless_checks[id] = :receiver
          dest, = context_target(call,locations)
        else
          direct = resolve(call,key,locations) unless Prism::LocalVariableReadNode === call.receiver
          dest, = direct || reviewed_target(call,path,key,locations) || context_target(call,locations)
        end
        next unless dest
        source = method_id(dest)
        next unless source != id && graph.rows.key?(source)
        @rootless_checks[id] = :linked if rootless
        # A resolves dispatch, not the result. Depend on the callee slot.
        needs = (path.requires - [:free_result]) | [:fixed_definitions,:body_identity] | @needs.to_a
        copy.rows[id] = [Edge.new(:return,source,nil,nil,needs,nil)]
        contracts[id] = @signatures unless @signatures.empty?
        gates.each { |gate| @review_routes[gate.source] = source }
      end
      [copy,*rest]
    end

    attr_reader :block_contexts, :block_matches

    # A block may execute on another self. Only the lexical constant
    # scope and expressions independent of self and block locals survive.
    def independent_expression?(expr)
      return false unless expr
      return true if LITERALS.key?(expr.type)
      case expr
      when Prism::ConstantReadNode, Prism::ConstantPathNode
        expr.slice.match?(/\A(?:::)?[A-Z]\w*(?:::[A-Z]\w*)*\z/)
      when Prism::CallNode
        !expr.block && !expr.attribute_write? && independent_expression?(expr.receiver) &&
          (expr.arguments&.arguments || []).all? { |a| independent_expression?(a) }
      when Prism::ArrayNode, Prism::HashNode, Prism::KeywordHashNode, Prism::AssocNode
        expr.compact_child_nodes.all? { |a| independent_expression?(a) }
      else false
      end
    end

    def index_block_contexts(scope,key)
      queue = scope.grep(Prism::BlockNode) + scope.grep(Prism::LambdaNode)
      queue.each do |node|
        next if %i[def_node class_node module_node singleton_class_node].include?(node.type)
        queue.concat(node.compact_child_nodes)
        next unless Prism::CallNode === node && independent_expression?(node.receiver)
        @block_contexts[node] = [key,Set.new,{}]
      end
    end

    def index_calls(tree)
      @block_contexts = {}
      @block_matches = Set.new
      @sites = ResponseRoute.nodes(tree).grep(Prism::CallNode).group_by(&:name)
      @contexts = {}
      @parent_sites = Hash.new { |h,k| h[k] = [] }
      @parent_targets = {}
      defs.each do |key,ds|
        next unless ds.one? && Prism::StatementsNode === ds.first.body
        d = ds.first
        parts = ResponseRoute.nodes(d)
        next if parts.any? { |n| n != d && %i[def_node class_node module_node singleton_class_node].include?(n.type) }
        next if parts.grep(Prism::CallNode).any? { |c| %i[binding eval local_variable_set].include?(c.name) }
        writes = parts.select { |n| n.type.to_s.match?(/local_variable_.*(write|target)/) }.group_by(&:name)
        local = dominating_locals(d.body,writes)
        # Writes and reflection above include nested blocks. Only call
        # ownership stops at a block boundary, since self can change there.
        scope = [d.body]
        scope.each do |node|
          next if Prism::BlockNode === node || Prism::LambdaNode === node
          scope.concat(node.compact_child_nodes)
        end
        parts.each do |node|
          next unless Prism::SuperNode === node || Prism::ForwardingSuperNode === node
          next if key[1] || key.last == "initialize"
          name = key.first.delete_prefix("::")
          chain = @modules.dig(name,"objects")
          next unless chain&.first == name && @modules.dig(name,"class")
          owner,eigen,info = lookup_chain(chain.drop(1),key.last)
          next unless Array === info && !eigen
          target = ["::#{owner}",false,key.last]
          # Reuse ordinary argument matching without changing the indexed AST.
          template = (@parent_template ||= Prism.parse("invoke()").value.statements.body.first)
          explicit = Prism::SuperNode === node
          site = template.copy(name: key.last.to_sym,location: node.location,
            arguments: explicit ? node.arguments : nil,block: node.block)
          @parent_sites[target] << site
          if explicit && scope.include?(node) && destination(key.first,site,key,d)
            @contexts[site] = [key,writes.keys.to_set,local]
          end
          @parent_targets[site] = [owner,eigen,info]
        end
        index_block_contexts(scope,key)
        scope.grep(Prism::CallNode).each do |call|
          @contexts[call] = [key,writes.keys.to_set,local]
        end
      end
      # Keep the original sites too. A literal message is a candidate,
      # never proof of native dispatch.
      @reflectors = {}
      %i[send public_send __send__].flat_map { |name| @sites.fetch(name,[]) }.each do |call|
        first,*rest = call.arguments&.arguments
        next unless Prism::SymbolNode === first || Prism::StringNode === first
        name = first.unescaped.to_sym
        site = call.copy(name: name,arguments: rest.empty? ? nil : call.arguments.copy(arguments: rest))
        (@sites[name] ||= []) << site
        @contexts[site] = @contexts[call] if @contexts.key?(call)
        @reflectors[site] = call.name
      end
    end

    def destination(type,call,key,d)
      name = type.delete_prefix("singleton(").delete_suffix(")").delete_prefix("::")
      if (message = @reflectors&.[](call))
        owner = message == :__send__ ? "BasicObject" : "Kernel"
        return false unless lookup(name,type.start_with?("singleton("),message.to_s) == [owner,false,0]
      end
      if (parent = @parent_targets&.[](call))
        owner,eigen,info = parent
      elsif key.last == "initialize"
        return false unless type == "singleton(#{key.first})" && lookup(name,true,"new") == ["Class",false,0]
        owner,eigen,info = lookup(name,false,"initialize")
      else
        owner,eigen,info = lookup(name,type.start_with?("singleton("),call.name.to_s)
      end
      # A different owner alone is insufficient: super may reach this body.
      unless ["::#{owner}",eigen] == key.take(2)
        chain = @modules.dig(name,type.start_with?("singleton(") ? "itself" : "objects")
        target = key.first.delete_prefix("::")
        target = "<#{target}>" if key[1]
        return :other if chain && !chain.include?(target) && (info == 0 || Array === info)
        return false
      end
      return false unless Array === info && info[2] == key.last
      line = d.location.start_line
      _,file,start = @locations.find { |limit,*| limit >= line }
      file && info[0] == "/runbox/app#{file}" && info[1] == line-start
    end

    def constructor_receivers(call,key)
      caller_key,_,locals = @contexts[call]
      recv = call.receiver
      if !recv || Prism::SelfNode === recv
        return unless caller_key && caller_key[1]
        return unless @modules.dig(caller_key.first.delete_prefix("::"),"class")
        return Set["singleton(#{caller_key.first})"]
      end
      class_aliases(recv,caller_key || key,locals || {})
    end

    def constructor_calls(key)
      name = key.first.delete_prefix("::")
      return :indirect if key[1] || @sites.key?(:initialize)
      return :subclass if @modules.any? { |k,m| k != name && m["objects"]&.include?(name) }
      calls = []
      @sites.fetch(:new,[]).each do |call|
        aliases = constructor_receivers(call,key)
        return :dynamic_new unless aliases
        calls << call if aliases.include?("singleton(#{key.first})")
      end
      calls
    end

    # Only bind explicit slots outside the expansion. The rest must absorb
    # every possible expansion length, including zero.
    def boundary_bindings(params,call)
      return unless Prism::RestParameterNode === params.rest
      args = call.arguments&.arguments || []
      return if args.any? { |a| Prism::ForwardingArgumentsNode === a }
      splats = args.each_index.select { |i| Prism::SplatNode === args[i] }
      return if splats.empty?
      first,last = splats.minmax
      return if first < params.requireds.size + params.optionals.size
      kw = Prism::KeywordHashNode === args.last ? 1 : 0
      return if args.size - last - 1 - kw < params.posts.size
      fixed = args.take(first) + args.drop(last + 1)
      nominal_bindings(params,call.copy(arguments: call.arguments.copy(arguments: fixed)))
    end

    # Revisit unresolved actuals through the complete indexed caller set.
    # Never discard a review gate, an inlined non-pass dependency or an
    # earlier result that only represents availability.
    def revisit_parameter?(edges)
      return true if edges.one? && %i[no_visible_call parameter_shape].include?(edges.first.stop)
      return false if edges.empty?
      return false unless edges.any? { |e| e.stop || e.source }
      edges.all? do |e|
        e.kind == :pass && !e.message && !e.requires.include?(:free_result) &&
          (!e.stop || %i[local_binding external_constructor external_call complex_call argument_shape].include?(e.stop))
      end
    end

    def implicit_receivers(id)
      throw :unknown unless @modules.dig(@key.first.delete_prefix("::"),"class")
      Set[@key[1] ? "singleton(#{@key.first})" : @key.first]
    end

    def actual_values(value) = evaluate(value)
    def receiver_only_argument?(id,values) = false

    def argument_batch(graph,tree,rbs)
      index_calls(tree) unless @sites
      @barriers = {}
      batch = {}
      defs.each do |key,ds|
        next unless ds.one? && (params = ds.first.parameters)
        params.compact_child_nodes.each do |p|
          next unless p.respond_to?(:name) && p.name
          id = parameter_id(key,p.name)
          edges = graph.rows.fetch(id,[])
          next unless !facts.key?(id) && revisit_parameter?(edges)
          linked = edges.none?(&:stop)
          covered = Set.new
          calls = key.last == "initialize" ? constructor_calls(key) : @sites.fetch(key.last.to_sym,[]) + @parent_sites.fetch(key,[])
          if Symbol === calls
            @barriers[id] = calls
            next
          end
          @barriers[id] = :absent
          next if calls.empty?
          @needs = Set[:fixed_definitions,:all_calls,:body_identity]
          @signatures = []
          @rbs = rbs
          @rebound = Set.new
          values = catch(:unknown) do
            calls.reduce(Set.new) do |out,call|
              @barriers[id] = :context
              @key,@written,@locals = @contexts.fetch(call) { @block_contexts.fetch(call) { throw :unknown } }
              @barriers[id] = :receiver
              recv = call.receiver
              (@receiver_shapes ||= {})[id] = recv&.type || :implicit
              if Prism::LocalVariableReadNode === recv
                write = @locals[recv.name]
                @receiver_shapes[id] = if write
                  [:local,write.value.type]
                elsif @written.include?(recv.name)
                  :non_dominating_write
                else
                  :no_write
                end
              end
              origin = Prism::LocalVariableReadNode === recv ? @locals[recv.name]&.value : recv
              (@argument_origins ||= {})[id] = [origin.location.start_offset,origin.location.end_offset] if Prism::CallNode === origin
              types = if !recv || Prism::SelfNode === recv
                        implicit_receivers(id)
                      elsif Prism::ConstantReadNode === recv || Prism::ConstantPathNode === recv
                        Set[seed(recv,@key,receiver: true) || throw(:unknown)]
                      else
                        receiver_values(recv)
                      end
              if call.safe_navigation?
                types = types - ["nil","::NilClass"]
                next out if types.empty? # No dispatch or argument evaluation.
              end
              @barriers[id] = :lookup
              routes = types.map { |t| destination(t,call,key,ds.first) }
              throw :unknown unless routes.all?
              next out unless routes.include?(true)
              @barriers[id] = :shape
              # A block occupies no positional slot. Keep splat and keyword checks.
              throw :unknown if call.attribute_write? || p == params.block
              plain = call.copy(block: nil,flags: 0)
              bindings = nominal_bindings(params,plain)
              bindings = boundary_bindings(params,plain) if bindings == :forwarded
              throw :unknown unless Hash === bindings && bindings.key?(p.name)
              @barriers[id] = :argument
              mode,value = bindings.fetch(p.name)
              if @block_contexts.key?(call)
                @barriers[id] = :block_actual
                throw :unknown if mode == :actual && !independent_expression?(value)
                @block_matches << [id,call.location.start_offset]
              end
              if mode == :default
                # Defaults execute in the callee, not in the caller.
                @barriers[id] = :default
                @key,@locals = key,{}
                nodes = ResponseRoute.nodes(params)
                throw :unknown if nodes.any? { |n| %i[block_node lambda_node return_node].include?(n.type) }
                throw :unknown if nodes.grep(Prism::CallNode).any? { |n| %i[binding eval local_variable_set].include?(n.name) }
                @written = nodes.filter_map { |n| n.name if n.type.to_s.match?(/local_variable_.*(write|target)/) }.to_set
              end
              covered << call.location.start_offset if linked
              out | actual_values(value)
            end
          end
          next unless values && !values.empty?
          if linked
            @barriers[id] = :coverage
            next unless covered.size == edges.size
            @needs.merge(edges.flat_map(&:requires))
          end
          next if receiver_only_argument?(id,values)
          @barriers[id] = :accepted
          batch[id] = [values,@needs.to_a,@signatures]
        end
      end
      batch
    end
  end
end
if $PROGRAM_NAME == __FILE__
  inputs = ARGV.each_slice(5).to_a
  runs = inputs.map { |root,project,*| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  rows = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  scans = []
  data = rows.map.with_index do |row,i|
    root,_,_,dir,gems = inputs[i]
    tree = Prism.parse(Input.read(root)).value
    audit = Chain::LateNames.new
    audit.inventory(dir,gems)
    p app: i, leaks: audit.leaks
    table = JSON.parse(File.read(File.join(dir,"out/table.json")))
    scans << Chain::NominalArguments.new(table,audit.named)
    Chain::CaseStrings.extend_row(row,tree)
  end
  trial = data.map.with_index do |row,i|
    scans[i].apply(row,Prism.parse(Input.read(inputs[i].first)).value,Chain::NominalArguments.locations(inputs[i].first),Chain::FixedContracts.load(inputs[i].first,inputs[i].last))
  end
  results = {original: Chain::PaidLimits.measure(data,nil),
             reserved: Chain::PaidLimits.measure(data,nil,reserved: 4),
             calls: Chain::PaidLimits.measure(trial,nil,reserved: 4)}
  p signatures: scans.flat_map { |s| s.contracts.values.flatten(1) }.uniq.size, direct: scans.sum { |s| s.contracts.size }, pending: scans.sum { |s| s.pending.size }
  projects = inputs.map { |args| args[2] }
  Chain::PaidLimits.report(data,results,projects)
  scans.each_with_index do |scan,i|
    labels = inventory(projects[i])
    graph = trial[i].first
    bound = scan.arguments.rows.keys.select { |id| graph.rows[id].equal?(scan.arguments.rows[id]) }
    results = graph.close.slice(*(scan.derived.keys | scan.body_added.keys | scan.contracts.keys | scan.added.keys | scan.returns.keys | bound))
    p app: i, verified: scan.verified.size, candidates: scan.arguments.rows.size,
      audit: results.map { |id,a| status,type = labels[id]; status == :typed ? (type == a.type ? :equal : :different) : status }.tally
  end
end
