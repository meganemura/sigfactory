# frozen_string_literal: true

require_relative "product_gem_bodies"
require_relative "product_slices"

module Chain
  # Compute a bound for every normal result, even if evaluating an
  # ignored input can fail. No observation of termination is required.
  class NormalResults < NominalSeeds
    include LexicalDeclarations
    attr_reader :audit,:contracts

    def index(root,pins)
      @pins = pins
      @flows = {}.compare_by_identity
      @files,@targets,@audit,@contracts = {},{},{},{}
      @hosts = Hash.new { |h,k| h[k]=[] }
      @modules.each do |klass,info|
        next unless info["class"]
        info.fetch("objects",[]).each { |owner| @hosts[owner] << klass }
      end
      Dir.glob("app/**/*.rb",base:root).sort.each do |path|
        next if path.include?("/vendor/")
        file = File.join(root,path)
        bodies(file).each do |key,d|
          (@targets[method_id(key)] ||= []) << [key,d,"/runbox/app/#{path}"]
        end
      end
      self
    end

    def bodies(file)
      @files[file] ||= begin
        result = Prism.parse_file(file)
        raise "invalid source" unless result.success?
        index_scopes(result.value)
        declarations(result.value)
      end
    end

    def invoke(host,eigen,node,depth)
      msg = node.name.to_s
      throw :stop,:dynamic if node.name==:method_missing || Requirements::REFLECTION.include?(node.name)
      entry = lookup(host,eigen,msg)
      throw :stop,:lookup unless entry
      @needs << :fixed_definitions
      owner,side,info = entry
      if entry==["Class",false,0] && eigen && msg=="new" && Graph.exact?("::#{host}")
        @needs << :ordinary_new
        return ["::#{host}"]
      end
      if info==0
        throw :stop,:native unless !node.arguments && !node.block
        type,sigs = @pins.invariant(owner,side,msg)
        throw :stop,:native unless type && @pins.resolve(owner,side,msg,0)&.first==Set[type]
        @used.merge(sigs)
        @needs << :rbs
        return [type]
      end
      throw :stop,:generated unless Array===info && info[2]==msg
      key = ["::#{owner}",side,msg]
      id = method_id(key)
      if info.first.to_s.start_with?("/runbox/app/app/")
        found = @targets.fetch(id,[])
        throw :stop,:definition unless found.one? && found[0][2]==info.first && found[0][1].location.start_line==info[1]
        return product(id) if opaque_source?(id)
        if Graph.exact?(@model.seeds[id])
          @sources << id
          return [@model.seeds[id]]
        end
        body = found.first[1]
      else
        pin = @pins.pinned_source(info.first.to_s)
        throw :stop,:pin unless Array===pin
        matches = bodies(pin.last).select { |k,d| k==key && d.location.start_line==info[1] }
        throw :stop,:definition unless matches.one?
        body = matches.first.last
        @needs << :pinned_gem_body
      end
      summarize(body,key,host,eigen,depth+1)
    end

    def receiver_terms(node,ctx) = value(node,ctx)

    def check_block(block)
      throw :stop,:block unless Prism::BlockNode===block
      throw :stop,:escape if ResponseRoute.nodes(block).any? { |n| %i[break_node return_node retry_node redo_node].include?(n.type) }
    end

    def send_result(node,ctx)
      key,host,eigen,depth = ctx
      if node.attribute_write?
        rhs = node.arguments&.arguments&.last
        throw :stop,:writer unless rhs && !node.safe_navigation?
        return value(rhs,ctx)
      end
      check_block(node.block) if node.block
      recv = node.receiver
      return invoke(host,eigen,node,depth) if !recv || Prism::SelfNode===recv
      if Prism::ConstantReadNode===recv || Prism::ConstantPathNode===recv
        type = seed(recv,key)
        throw :stop,:constant unless type&.start_with?("singleton(::")
        @needs << :constant_identity
        return invoke(type.delete_prefix("singleton(::").delete_suffix(")"),true,node,depth)
      end
      receiver_terms(recv,ctx).uniq.flat_map do |type|
        dispatch_term(type,node,depth)
      end
    end

    def dispatch_term(type,node,depth)
      throw :stop,:opaque_receiver unless String===type
      return ["nil"] if type=="nil" && node.safe_navigation?
      klass = {"true"=>"TrueClass","false"=>"FalseClass","nil"=>"NilClass"}.fetch(type,type.delete_prefix("::"))
      hosts = type=="bool" ? %w[TrueClass FalseClass] : @hosts.fetch(klass,[])
      throw :stop,:host if hosts.empty?
      @needs << :host_coverage
      hosts.flat_map { |h| invoke(h,false,node,depth) }
    end

    def opaque_source?(_id) = false
    def complete?(term) = Graph.exact?(term)
    def eligible?(_id) = true

    def link(graph,id,term)
      graph.add(id,:independent_exit,literal:term,requires:@needs.to_a)
    end

    def product(id)
      type = @model.seeds[id]
      throw :stop,:unknown_input unless Graph.exact?(type)
      @sources << id
      [type]
    end

    def incoming(name,ctx)
      key,_,_,_,body = ctx
      throw :stop,:gem_input unless @targets[method_id(key)]&.any? { |_,d,_| d.equal?(body) }
      product(parameter_id(key,name))
    end

    def local(node,ctx)
      key,_,_,_,body = ctx
      flow = @flows.fetch(body) { @flows[body] = ExitSlice.analyze(body) }
      origins = flow&.values&.fetch(node,nil)
      throw :stop,:flow unless origins && !origins.empty?
      origins.flat_map do |origin|
        case origin
        when ExitSlice::Param then incoming(origin.name,ctx)
        when :nil then ["nil"]
        when :unknown then throw :stop,:capture
        else
          throw :stop,:cycle if origin.equal?(node)
          value(origin,ctx)
        end
      end
    end

    def stored(node,ctx)
      key,_,eigen,_,body = ctx
      throw :stop,:storage if eigen || !@targets[method_id(key)]&.any? { |_,d,_| d.equal?(body) }
      @needs << :field_identity
      product(field(key,node.name)) + ["nil"]
    end

    def value(node,ctx)
      @steps += 1
      throw :stop,:limit if @steps>500
      return ["nil"] unless node
      return [LITERALS.fetch(node.type)] if LITERALS.key?(node.type)
      case node
      when Prism::LocalVariableReadNode then local(node,ctx)
      when Prism::InstanceVariableReadNode then stored(node,ctx)
      when Prism::InstanceVariableOrWriteNode then stored(node,ctx)+value(node.value,ctx)
      when Prism::InterpolatedStringNode then ["::String"]
      when Prism::InterpolatedSymbolNode then ["::Symbol"]
      when Prism::RegularExpressionNode,Prism::InterpolatedRegularExpressionNode then ["::Regexp"]
      when Prism::StatementsNode then value(node.body.last,ctx)
      when Prism::ParenthesesNode then value(node.body,ctx)
      when Prism::ElseNode then value(node.statements,ctx)
      when Prism::IfNode then value(node.statements,ctx)+value(node.subsequent,ctx)
      when Prism::UnlessNode then value(node.statements,ctx)+value(node.else_clause,ctx)
      when Prism::CaseNode
        node.conditions.flat_map { |arm| value(arm.statements,ctx) }+value(node.else_clause,ctx)
      when Prism::BeginNode
        values = value(node.else_clause || node.statements,ctx)
        handler = node.rescue_clause
        while handler
          values += value(handler.statements,ctx)
          handler = handler.subsequent
        end
        values
      when Prism::RescueModifierNode then value(node.expression,ctx)+value(node.rescue_expression,ctx)
      when Prism::AndNode
        # Only the falsey part of the unknown left operand can escape.
        @needs << :falsey_projection
        ["nil","false"]+value(node.right,ctx)
      when Prism::OrNode
        (value(node.left,ctx)-["nil","false"])+value(node.right,ctx)
      when Prism::ReturnNode then []
      when Prism::LocalVariableWriteNode,Prism::InstanceVariableWriteNode then value(node.value,ctx)
      when Prism::CallNode then send_result(node,ctx)
      when Prism::SelfNode
        throw :stop,:singleton if ctx[2]
        ["::#{ctx[1]}"]
      else throw :stop,node.type
      end
    end

    def summarize(body,key,host,eigen,depth)
      throw :stop,:recursion if depth>10
      ctx = [key,host,eigen,depth,body]
      parts = ResponseRoute.nodes(body)
      throw :stop,:nested if parts.any? { |n| n!=body && ExitSlice::NEST.include?(n.type) }
      throw :stop,:dynamic if parts.grep(Prism::CallNode).any? { |c| Requirements::REFLECTION.include?(c.name) }
      results = parts.grep(Prism::ReturnNode).flat_map do |ret|
        args = ret.arguments&.arguments || []
        throw :stop,:tuple if args.size>1
        value(args.first,ctx)
      end
      (results+value(body.body,ctx)).uniq
    end

    def proof(id)
      hits = @targets.fetch(id,[])
      throw :stop,:definition unless hits.one?
      key,body,path = hits.first
      owner = key.first.delete_prefix("::")
      @steps,@sources,@needs,@used = 0,Set.new,Set[:body_identity,:independent_exit],Set.new
      hosts = @hosts.fetch(owner,[]).dup
      hosts << owner if key[1]
      throw :stop,:host if hosts.empty?
      expected = [owner,key[1],[path,body.location.start_line,key.last]]
      throw :stop,:definition unless lookup(owner,key[1],key.last)==expected
      @needs.merge(%i[fixed_definitions host_coverage])
      types = hosts.uniq.flat_map { |h| summarize(body,key,h,key[1],0) }.uniq
      throw :stop,:empty if types.empty? || types.any? { |t| !complete?(t) }
      types
    end

    def apply(model)
      @model = model
      graph = Graph.new
      graph.rows.merge!(model.graph.rows)
      model.targets.grep(/^m:/).each do |id|
        next if model.missing.include?(id) || !model.requirements.fetch(id).empty?
        next unless eligible?(id)
        status = catch(:stop) { proof(id) }
        audit[id] = status
        next unless Array===status
        contracts[id] = @used.to_a
        graph.rows[id] = graph.rows.fetch(id,[]).select { |e| e.kind==:gate }
        status.each { |t| link(graph,id,t) }
        @sources.each { |s| graph.add(id,:receiver_evidence,source:s) }
      end
      copy = model.dup
      copy.instance_variable_set(:@graph,graph)
      copy.instance_variable_set(:@requirements,nil)
      copy
    end
  end
end
