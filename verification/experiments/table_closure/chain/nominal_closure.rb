# frozen_string_literal: true

require_relative "nominal_body"

module Chain
  class NominalClosure < NominalBody
    attr_reader :rounds, :derived, :facts

    def fetch_types(id)
      values = facts[id]
      throw :unknown unless values
      @needs.merge(@premises.fetch(id,[]))
      @signatures |= @proofs.fetch(id,[])
      values
    end

    def block_result(*) = throw(:unknown)

    attr_reader :reader_fields, :reader_dependencies

    # The external token is shared across occurrences. Preserve it as a
    # decision option and only supply a conditional alternative producer.
    def reader_trial(row)
      graph,ids,extra,*rest = row
      copy = Graph.new
      copy.rows.merge!(graph.rows)
      @reader_dependencies = {}
      reader_fields.each do |(owner,name),field_id|
        next if @dynamic.include?("::#{owner}")
        token = "external:" + JSON.generate([["::#{owner}",false,name],nil])
        @reader_dependencies[token] = field_id
        next unless extra.include?(token) && graph.rows.key?(field_id)
        edges = graph.rows.fetch(token,[])
        next unless edges.one? && edges.first.stop == :outside && edges.first.kind == :contract
        needs = %i[standard_reader_at_load fixed_definitions after_initialization all_stores field_identity]
        copy.rows[token] = [Edge.new(:contract,field_id,nil,nil,needs,nil)]
      end
      [copy,ids,extra,*rest]
    end

    attr_writer :standard_reader_at_load

    def index_scopes(node,nesting = [])
      super
      return unless Prism::ClassNode === node && Prism::StatementsNode === node.body
      path = node.constant_path.slice
      return if !nesting.empty? && path.include?("::")
      owner = [nesting.first,path.delete_prefix("::")].compact.join("::")
      return unless @modules.dig(owner,"class")
      node.body.body.grep(Prism::CallNode).each do |decl|
        next unless %i[attr_reader attr_accessor].include?(decl.name) && !decl.receiver && !decl.block
        next unless lookup(owner,true,decl.name.to_s) == ["Module",false,0]
        line = decl.location.start_line
        _,file,start = @reader_locations.find { |limit,*| limit >= line }
        next unless file && decl.location.end_line == line && decl.location.slice_lines.strip == decl.slice.strip
        args = decl.arguments&.arguments
        next unless args && args.all? { |a| Prism::SymbolNode === a }
        args.each do |arg|
          name = arg.unescaped
          next unless name.match?(/\A[a-zA-Z_]\w*\z/)
          info = ["/runbox/app#{file}",line-start,name]
          next unless lookup(owner,false,name) == [owner,false,info]
          @reader_fields[[owner,name]] = "v:::#{owner}@#{name}"
        end
      end
    end

    attr_reader :shared_uses

    def shared_result(owner,eigen,call)
      token = "external:" + JSON.generate([["::#{owner}",eigen,call.name.to_s],nil])
      return unless %i[verified literal].include?(external_status[token]) && facts.key?(token)
      args = expanded_call(call).arguments&.arguments || []
      return if args.any? { |n| %i[splat_node forwarding_arguments_node].include?(n.type) }
      @shared_uses[token] << call.location.start_offset
      fetch_types(token)
    end

    # Cache the exit expressions, never the caller-specific actuals.
    def projection_exits(d)
      return unless Prism::StatementsNode === d.body && d.parameters
      return unless d.parameters.compact_child_nodes.all? { |p|
        Prism::RequiredParameterNode === p || Prism::RequiredKeywordParameterNode === p
      }
      nodes = ResponseRoute.nodes(d.body)
      return if nodes.any? do |n|
        n.type.to_s.match?(/write|target/) ||
          %i[block_node lambda_node def_node class_node module_node singleton_class_node
            rescue_node ensure_node retry_node break_node redo_node].include?(n.type) ||
          (Prism::CallNode === n && %i[eval binding local_variable_set].include?(n.name))
      end
      (nodes.grep(Prism::ReturnNode) + [d.body.body.last]).uniq
    end

    def projected_exit(expr,bindings)
      case expr
      when nil then Set["nil"]
      when Prism::StatementsNode
        projected_exit(expr.body.last,bindings)
      when Prism::IfNode, Prism::UnlessNode
        other = Prism::IfNode === expr ? expr.subsequent : expr.else_clause
        projected_exit(expr.statements,bindings) | projected_exit(other,bindings)
      when Prism::ElseNode then projected_exit(expr.statements,bindings)
      when Prism::CaseNode
        expr.conditions.reduce(projected_exit(expr.else_clause,bindings)) do |out,arm|
          out | projected_exit(arm.statements,bindings)
        end
      when Prism::ReturnNode
        args = expr.arguments&.arguments || []
        throw :unknown if args.size > 1
        projected_exit(args.first,bindings)
      when Prism::LocalVariableReadNode
        mode,arg = bindings[expr.name]
        throw :unknown unless expr.depth.zero? && mode == :actual
        evaluate(arg)
      else
        Set[LITERALS.fetch(expr.type) { throw :unknown }]
      end
    end

    # One checked hop only. Never evaluate gem expressions in app scope.
    def nested_gem_exit(type,call,proof)
      message = call.name.to_s
      return [nil] if %w[method_missing send __send__ public_send eval initialize].include?(message)
      name = type.delete_prefix("singleton(").delete_suffix(")").delete_prefix("::")
      name = {"true"=>"TrueClass","false"=>"FalseClass","nil"=>"NilClass"}.fetch(name,name)
      owner,eigen,info = lookup(name,type.start_with?("singleton("),message)
      args,keys = contract_arguments(call)
      return [nil] unless args && info
      actual = args.map { |arg| LITERALS[arg.type] }
      if info == 0
        answer = @rbs.resolve(owner,eigen,message,args.size,actual,receiver: type,keywords: keys)
      elsif Array === info && info[2] == message && info.first.to_s.start_with?("/runbox/gems/")
        answer = @rbs.gem_contract(info.first,owner,eigen,message,actual: actual,receiver: type,keywords: keys)
        if answer == :no_signature_files
          pair = @rbs.pinned_source(info.first)
          return [nil] unless Array === pair
          values = gem_literal(pair.last,info[1],message,call: call,receiver: type)
          return Set === values ? values.to_a : [nil]
        end
      end
      return [nil] unless Array === answer
      proof.concat(answer.last)
      answer.first.to_a
    end

    def dispatch(type,call)
      name = type.delete_prefix("singleton(").delete_suffix(")").delete_prefix("::")
      name = {"true"=>"TrueClass","false"=>"FalseClass","nil"=>"NilClass"}.fetch(name,name)
      owner,eigen,info = lookup(name,type.start_with?("singleton("),call.name.to_s)
      @needs << :fixed_definitions
      if info == 0
        if type.start_with?("singleton(") && call.name == :new && !call.block && [owner,eigen] == ["Class",false]
          return Set["::#{name}"]
        end
        args,keywords = contract_arguments(call)
        throw :unknown unless args
        values,used = @rbs.resolve(owner,eigen,call.name.to_s,args.size,args.map { |arg| LITERALS[arg.type] },block: !!call.block,receiver: type,keywords: keywords)
        throw :unknown unless values
        @signatures |= used
        @needs << :rbs
        return values
      end
      return block_result(owner,eigen,info,call) if call.block
      throw :unknown unless Array === info && info[2] == call.name.to_s
      if !eigen && type == "::#{owner}" && !call.arguments && (id = reader_fields[[owner,info[2]]])
        throw :unknown unless @standard_reader_at_load
        @needs << :standard_reader_at_load
        throw :unknown if @key.last == "initialize" || @dynamic.include?(type)
        @needs << :after_initialization << :all_stores << :field_identity
        return fetch_types(id)
      end
      shared = shared_result(owner,eigen,call)
      return shared if shared
      if info.first.to_s.start_with?("/runbox/gems/") && @rbs.respond_to?(:gem_contract)
        args,keywords = contract_arguments(call)
        throw :unknown unless args
        answer = @rbs.gem_contract(info.first,owner,eigen,info[2],actual: args.map { |a| LITERALS[a.type] },receiver: type,keywords: keywords)
        (@gem_checks ||= {})[call.location.start_offset] = Array === answer ? :resolved : answer
        if answer == :no_signature_files
          pair = @rbs.pinned_source(info.first)
          throw :unknown unless Array === pair
          proof = []
          result = gem_literal(pair.last,info[1],info[2],call: call,receiver: type) do |target,inner|
            nested_gem_exit(target,inner,proof)
          end
          (@gem_bodies ||= {})[call.location.start_offset] = Set === result ? :resolved : result
          throw :unknown unless Set === result
          @signatures |= proof
          @needs << :rbs unless proof.empty?
          @needs << :body_identity << :ordinary_control << :exit_coverage
          return result
        end
        throw :unknown unless Array === answer
        values,used = answer
        @signatures |= used
        @needs << :rbs
        return values
      end
      dest = ["::#{owner}",eigen,info[2]]
      throw :unknown unless defs.key?(dest) && defs[dest].one?
      d = defs[dest].first
      line = d.location.start_line
      _,file,start = @locations.find { |limit,*| limit >= line }
      throw :unknown unless file && info[0] == "/runbox/app#{file}" && info[1] == line-start
      bindings = nominal_bindings(d.parameters,call)
      throw :unknown unless Hash === bindings
      @projection_cache ||= {}
      exits = @projection_cache.fetch(d) { @projection_cache[d] = projection_exits(d) }
      if exits
        @needs << :body_identity << :ordinary_control
        projected = catch(:unknown) do
          exits.reduce(Set.new) { |out,expr| out | projected_exit(expr,bindings) }
        end
        return projected if projected
      end
      fetch_types(method_id(dest))
    end

    # Keep singleton class objects internal to receiver lookup.
    def class_aliases(node,key,locals)
      case node
      when Prism::LocalVariableReadNode
        write = locals[node.name]
        return unless node.depth.zero? && write && write.location.end_offset <= node.location.start_offset
        class_aliases(write.value,key,locals)
      when Prism::ConstantReadNode, Prism::ConstantPathNode
        type = seed(node,key)
        Set[type] if type&.start_with?("singleton(")
      when Prism::IfNode
        left = class_aliases(node.statements,key,locals)
        right = class_aliases(node.subsequent,key,locals)
        left | right if left && right
      when Prism::ElseNode then class_aliases(node.statements,key,locals)
      when Prism::StatementsNode then class_aliases(node.body.last,key,locals)
      end
    end

    attr_reader :container_returns

    def container_exits(d)
      return unless Prism::StatementsNode === d.body
      nodes = ResponseRoute.nodes(d.body)
      return if nodes.any? { |n| %i[def_node lambda_node block_node rescue_node ensure_node
        break_node redo_node retry_node class_node module_node singleton_class_node].include?(n.type) }
      exits = nodes.grep(Prism::ReturnNode) + [d.body.body.last]
      kinds = exits.map do |expr|
        if Prism::ReturnNode === expr
          args = expr.arguments&.arguments
          return unless args&.one?
          expr = args.first
        end
        case expr
        when Prism::ArrayNode then "::Array"
        when Prism::HashNode then "::Hash"
        else return
        end
      end
      kinds.to_set
    end

    def receiver_values(node)
      # Follow only dominating writes. Never install the erased container
      # as a fact for a parameter, local, field or method return.
      source = node
      while Prism::LocalVariableReadNode === source
        write = @locals[source.name]
        break unless source.depth.zero? && write && write.location.end_offset <= source.location.start_offset
        source = write.value
      end
      return Set["::Array"] if Prism::ArrayNode === source
      return Set["::Hash"] if Prism::HashNode === source
      if Prism::CallNode === source && (!source.receiver ||
          %i[self_node constant_read_node constant_path_node].include?(source.receiver.type))
        dest, = resolve(source,@key,@locations)
        if dest && container_returns.key?(dest)
          @needs << :body_identity << :ordinary_control << :fixed_definitions
          return container_returns.fetch(dest)
        end
      end
      if @rbs && Prism::CallNode === source
        values,used = contract(source,@key,@rbs,intermediate: true)
        if values && values.intersect?(Set["::Array","::Hash"])
          @needs << :fixed_definitions << :rbs
          @signatures |= used
          return values
        end
      end
      aliases = class_aliases(node,@key,@locals)
      return evaluate(node) unless aliases
      @needs << :fixed_definitions
      aliases
    end

    def evaluate(node)
      return super unless @iterating
      # Preserve class objects across method boundaries for dispatch only.
      # Graph.exact? excludes singleton values from the scored rows.
      if Prism::ConstantReadNode === node || Prism::ConstantPathNode === node
        type = seed(node,@key)
        if type&.start_with?("singleton(")
          @needs << :fixed_definitions
          return Set[type]
        end
      end
      if Prism::LocalVariableReadNode === node && !@locals.key?(node.name)
        throw :unknown if @written.include?(node.name) || !node.depth.zero?
        return fetch_types(parameter_id(@key,node.name))
      end
      if Prism::InstanceVariableReadNode === node
        throw :unknown if @key[1] || @dynamic.include?(@key.first)
        @needs << :after_initialization << :all_stores << :field_identity
        return fetch_types(field(@key,node.name))
      end
      return super unless Prism::CallNode === node
      throw :unknown if (node.block && !inline_block?(node.block)) || node.attribute_write? || node.safe_navigation? ||
        %i[method_missing send public_send __send__ eval initialize].include?(node.name)
      if (type = seed(node,@key))
        @needs << :fixed_definitions
        return Set[type]
      end
      recv = node.receiver
      types = if !recv || Prism::SelfNode === recv
                throw :unknown unless @modules.dig(@key.first.delete_prefix("::"),"class")
                Set[@key[1] ? "singleton(#{@key.first})" : @key.first]
              elsif Prism::ConstantReadNode === recv || Prism::ConstantPathNode === recv
                Set[seed(recv,@key,receiver: true) || throw(:unknown)]
              else
                receiver_values(recv)
              end
      types = (types - ["bool"]) | ["true","false"] if types.include?("bool")
      types.reduce(Set.new) { |out,t| out | dispatch(t,node) }
    end

    attr_reader :joined_inputs

    # Reuse only complete value paths. A review or receiver availability
    # placeholder carries no result type even if its source is known.
    def join_inputs(graph)
      graph.rows.each do |id,edges|
        next if facts.key?(id) || edges.empty?
        next unless edges.all? do |e|
          %i[return pass write].include?(e.kind) && !e.stop && !e.message &&
            !e.requires.include?(:free_result) &&
            (e.source ? facts.key?(e.source) : Graph.exact?(e.literal))
        end
        values = edges.flat_map { |e| e.source ? facts.fetch(e.source).to_a : [e.literal] }.to_set
        next unless values.size > 1 && values.all? { |t| Graph.exact?(t) }
        sources = edges.filter_map(&:source)
        @premises[id] = edges.flat_map(&:requires) | sources.flat_map { |s| @premises.fetch(s,[]).to_a }
        @proofs[id] = sources.flat_map { |s| @proofs.fetch(s,[]) }.uniq
        @joined_inputs[id] = @facts[id] = values
      end
    end

    def argument_batch(graph,tree,rbs) = {}

    def apply(row,tree,locations,rbs)
      @reader_fields = {}
      @reader_locations = locations
      graph,*rest = super
      @locations = locations
      @container_returns = {}
      defs.each do |key,ds|
        next unless ds.one? && !%w[initialize method_missing send public_send __send__ eval].include?(key.last)
        kinds = container_exits(ds.first)
        @container_returns[key] = kinds if kinds
      end
      @shared_uses = Hash.new { |h,k| h[k] = Set.new }
      @facts = {}
      @joined_inputs = {}
      @proofs = contracts.dup
      @premises = {}
      @derived = {}
      @rounds = []
      @iterating = true
      loop do
        size = facts.size
        fresh = Graph.new
        fresh.rows.merge!(graph.rows)
        fresh.close.each do |id,answer|
          next if answer.requires.include?(:free_result)
          @facts[id] ||= Set[answer.type]
          @premises[id] = answer.requires
        end
        join_inputs(graph)
        batch = argument_batch(graph,tree,rbs)
        defs.each do |key,ds|
          next unless ds.one? && key.last != "initialize"
          id = method_id(key)
          next if facts.key?(id) || !graph.rows.key?(id)
          edges = graph.rows[id]
          next unless edges.any? && edges.all? { |e| %i[return gate].include?(e.kind) }
          @written = ResponseRoute.nodes(ds.first).filter_map do |n|
            n.name if n.type.to_s.match?(/local_variable_.*(write|target)/)
          end.to_set
          values = exits(ds.first,key,rbs)
          next unless values && !values.empty?
          batch[id] = [values,@needs.to_a,@signatures]
        end
        batch.each do |id,(values,needs,sigs)|
          @facts[id] = values
          @proofs[id] = sigs
          @premises[id] = needs
          next unless values.one? && Graph.exact?(values.first)
          @derived[id] = values.first
          contracts[id] = sigs unless sigs.empty?
          graph.rows[id] = [Edge.new(id.start_with?("p:") ? :pass : :return,nil,values.first,nil,needs,nil)]
        end
        break if facts.size == size
        rounds << batch.size
      end
      out = Graph.new
      out.rows.merge!(graph.rows)
      [out,*rest]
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
    scans << Chain::NominalClosure.new(table,audit.named)
    Chain::CaseStrings.extend_row(row,tree)
  end
  trial = data.map.with_index do |row,i|
    scans[i].apply(row,Prism.parse(Input.read(inputs[i].first)).value,Chain::NominalClosure.locations(inputs[i].first),Chain::FixedContracts.load(inputs[i].first,inputs[i].last))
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
