# frozen_string_literal: true

require_relative "product_slices"
require_relative "binding"
require_relative "marker_audit"
require_relative "replay_coverage"

module Chain
  # Rebuild refused arguments from the product's actual call set. The
  # refusal is a locator, never itself evidence of a type.
  class ArgumentReplay < ReplayCoverage
    attr_reader :outcomes, :stats

    def initialize(table,late)
      super()
      @lookup = NominalSeeds.new(table,late)
      @modules = table.fetch("modules")
      @sites = Hash.new { |h,k| h[k] = [] }
      @positions = {}.compare_by_identity
      @files = {}.compare_by_identity
      @scope = {}.compare_by_identity
      @blocks = Set.new
      @facts = {}
      @formals = {}
      @flows = {}
      @outcomes = {}
      @stats = {}
    end

    def index(path,tree,document)
      scan(tree)
      @lookup.index_scopes(tree)
      @facts[path] = document.fetch("calls",[]).group_by do |c|
        [*c.fetch("start").values_at("line","column"),*c.fetch("end").values_at("line","column"),c["method_name"]]
      end
      ResponseRoute.nodes(tree).each do |node|
        next unless Prism::CallNode === node
        @sites[[path,node.location.start_line,node.name.to_s]] << node
        @positions[node] = [path,node.location.start_offset,node.location.end_offset]
      end
      defs.each do |key,bodies|
        bodies.each do |body|
          next if @files.key?(body)
          @files[body] = path
          body.parameters&.compact_child_nodes&.each do |param|
            next unless param.respond_to?(:name) && param.name
            @formals[parameter_id(key,param.name)] = [key,param]
          end
          next unless body.body
          parts = ResponseRoute.nodes(body.body)
          parts.grep(Prism::BlockNode).each { |b| @blocks.merge(ResponseRoute.nodes(b).grep(Prism::CallNode)) }
          parts.grep(Prism::CallNode).each do |call|
            @scope[call] = @scope.key?(call) ? nil : key
          end
        end
      end
      self
    end

    def self.read(root,document,table,late)
      scan = new(table,late)
      Dir.glob("{app,lib}/**/*.rb",base: root).sort.each do |path|
        parsed = Prism.parse_file(File.join(root,path))
        next unless parsed.success?
        scan.index(path,parsed.value,document.fetch(path,{}))
      end
      scan
    end

    def fact(call)
      path = @positions.fetch(call).first
      loc = call.location
      group = @facts.fetch(path)[[loc.start_line,loc.start_character_column,
        loc.end_line,loc.end_character_column,call.name.to_s]]
      group.first if group&.one?
    end

    def gate(label)
      @fees << "review:trace:"+JSON.generate(label)
    end

    def add(kind,source: nil,literal: nil,needs: [])
      throw :stop,:outside if source && !@model.graph.rows.key?(source)
      @edges << Edge.new(kind,source,literal,nil,needs | %i[product_trace all_calls argument_binding],nil)
    end

    def exact_entry?(key,call)
      return false unless key && defs.fetch(key,[]).one?
      return false unless @modules.dig(key.first.delete_prefix("::"),"class")
      entry = @lookup.lookup(key[0].delete_prefix("::"),key[1],call.name.to_s)
      return false unless entry && entry.take(2)==[key[0].delete_prefix("::"),key[1]]
      body = defs.fetch(key).first
      entry.last == ["/runbox/app/"+@files.fetch(body),body.location.start_line,call.name.to_s]
    end

    def constant_target(call,scope)
      return unless scope && (Prism::ConstantReadNode === call.receiver || Prism::ConstantPathNode === call.receiver)
      type = @lookup.seed(call.receiver,scope,receiver: true)
      return unless type&.start_with?("singleton(::")
      klass = type.delete_prefix("singleton(::").delete_suffix(")")
      ctor = call.name == :new
      return if ctor && @lookup.lookup(klass,true,"new") != ["Class",false,0]
      name = ctor ? "initialize" : call.name.to_s
      entry = @lookup.lookup(klass,!ctor,name)
      return unless entry && Array === entry.last && entry.last[2] == name
      target = ["::"+entry.first,entry[1],name]
      return unless defs.fetch(target,[]).one?
      body = defs.fetch(target).first
      target if entry.last == ["/runbox/app/"+@files.fetch(body),body.location.start_line,name]
    end

    def dispatch(call,scope,key)
      return :fixed_definitions if scope && constant_target(call,scope)==key
      if scope.nil? || !(call.receiver.nil? || Prism::SelfNode === call.receiver) ||
         scope.take(2)!=key.take(2) || !exact_entry?(key,call)
        gate([:dispatch,*@positions.fetch(call)])
        :reviewed_dispatch
      else
        :fixed_definitions
      end
    end

    def producer(node,scope)
      if node==:nil
        add(:actual,literal: "nil")
      elsif ExitSlice::Param === node
        add(:actual,source: parameter_id(scope,node.name),needs: [:body_identity])
      elsif Prism::InstanceVariableReadNode === node
        throw :stop,:class_field if scope[1]
        add(:actual,source: field(scope,node.name),needs: %i[field_identity after_initialization all_stores])
      elsif Prism::CallNode === node
        throw :stop,:dynamic if node.block || Requirements::REFLECTION.include?(node.name) ||
          %i[method_missing public_send __send__ send].include?(node.name)
        if node.name==:new && (type = @lookup.seed(node,scope))
          return add(:actual,literal: type,needs: %i[constant_identity fixed_definitions ordinary_new])
        end
        row = fact(node)
        dest = row && row["kind"]=="typed" && row["method_decls"]&.one? && row["method_decls"].first
        key = origin(node,scope)
        if dest
          id = "m:"+dest
          key = @methods[id]
        elsif key && defs.fetch(key,[]).one? && node.name != :new
          id = method_id(key)
        else
          throw :stop,:producer
        end
        throw :stop,:producer unless key && defs.fetch(key,[]).one? && key.last == node.name.to_s
        add(:actual,source: id,needs: [dispatch(node,scope,key),:normal_result])
        add(:actual,literal: "nil") if node.safe_navigation?
      elsif node.respond_to?(:type) && (literal = ProductCallers::TYPES[node.type])
        add(:actual,literal: literal)
      else
        throw :stop,:unknown
      end
    end

    def expression(node,scope)
      literal = ProductCallers::TYPES[node.type]
      return add(:actual,literal: literal) if literal
      throw :stop,:scope unless scope && defs.fetch(scope,[]).one?
      flow = @flows[scope] ||= ExitSlice.analyze(defs.fetch(scope).first)
      values = flow&.values&.fetch(node,nil)
      values ||= Set[node] if Prism::CallNode === node || Prism::InstanceVariableReadNode === node
      throw :stop,:flow unless values && !values.empty?
      values.each { |leaf| producer(leaf,scope) }
    end

    def incoming(site,key,param,loose: false)
      path,line,name,_,receiver,reached,_,_,spread,matched = site
      # A checker may advertise a generated class-side forwarding
      # signature for an instance method. No implicit proxy transfer.
      unless name=="new" && key.last=="initialize"
        expected = method_id(key).delete_prefix("m:")
        throw :stop,:proxy if !loose && !Array(reached).include?(expected)
        throw :stop,:proxy if !key[1] && receiver.to_s.start_with?("singleton(")
      end
      throw :stop,:spread if spread || !matched || !matched.key?(param.name.to_s)
      calls = @sites.fetch([path,line,name],[])
      throw :stop,:position unless calls.one?
      call = calls.first
      throw :stop,:destination unless name==key.last || (name=="new" && key.last=="initialize")
      block = @blocks.include?(call)
      scope = @scope[call]
      verified = constant_target(call,scope) unless block
      if verified && verified != key
        throw :stop,:inconsistent unless loose
        @excluded = true
        return
      end
      binding = Binding.match(defs[key].first.parameters.copy(block: nil),call.copy(block: nil),
        expand_rest: true,positional_hash: true)
      throw :stop,:binding unless Hash === binding && binding.key?(param.name)
      mode,node = binding.fetch(param.name)
      throw :stop,:binding unless (mode==:default)==matched.fetch(param.name.to_s).nil?
      assumption = dispatch(call,block ? nil : scope,key)
      start = @edges.size
      throw :stop,:default if mode==:default && !ProductCallers::TYPES.key?(node.type)
      if block && !ProductCallers::TYPES.key?(node.type)
        # Block self may have changed. A captured formal is independent
        # of it when it is not shadowed or written after block creation.
        throw :stop,:block unless scope && defs.fetch(scope,[]).one? && Prism::LocalVariableReadNode === node
        flow = @flows[scope] ||= ExitSlice.analyze(defs.fetch(scope).first)
        leaves = flow&.values&.fetch(node,nil)
        throw :stop,:block unless leaves && !leaves.empty? && leaves.all? { |v| ExitSlice::Param === v }
        leaves.each { |leaf| producer(leaf,scope) }
      else
        expression(node,mode==:default ? key : scope)
      end
      @edges.drop(start).each do |edge|
        edge.requires << assumption unless edge.requires.include?(assumption)
        edge.requires << :ordinary_new if name=="new" && key.last=="initialize"
      end
    end

    def attempt(id,history,reason)
      key,param = @formals.fetch(id) { throw :stop,:formal }
      throw :stop,:definition unless defs.fetch(key,[]).one?
      throw :stop,:rest unless %i[required_parameter_node optional_parameter_node required_keyword_parameter_node optional_keyword_parameter_node].include?(param.type)
      throw :stop,:factory if key.last=="initialize" && @factory_owners.include?(key.first)
      record = history.last
      throw :stop,:trace unless record && record.first==reason
      _,parameters,_,sure,loose = record
      kinds = {required_parameter_node: "req",optional_parameter_node: "opt",
        required_keyword_parameter_node: "keyreq",optional_keyword_parameter_node: "key"}
      source = defs.fetch(key).first.parameters
      tracked = source.compact_child_nodes.filter_map do |node|
        [kinds[node.type],node.name.to_s] if kinds.key?(node.type)
      end
      throw :stop,:formals unless tracked == parameters.select { |kind,_| kinds.value?(kind) }
      throw :stop,:anchor if sure.empty?
      sites = sure + loose
      @stats[id] = [sure.size,loose.size,sites.count { |c| c.last&.fetch(param.name.to_s,nil)=="untyped" }]
      gate([:coverage,method_id(key)])
      @excluded = false
      sure.each { |site| incoming(site,key,param) }
      loose.each { |site| incoming(site,key,param,loose: true) }
      @edges.each { |e| e.requires.concat(%i[constant_identity fixed_definitions]).uniq! } if @excluded
      throw :stop,:empty if @edges.empty?
      :linked
    end

    def apply(model,reasons,traces)
      @model = model
      @factory_owners = factory_owners
      @methods = defs.keys.to_h { |k| [method_id(k),k] }
      graph = Graph.new
      graph.rows.merge!(model.graph.rows)
      prices = model.prices.dup
      reasons.each do |id,reason|
        next unless model.targets.include?(id) && !model.missing.include?(id) && model.requirements.fetch(id).empty?
        next unless MarkerAudit.cause(reason)=="argument the checker typed untyped at a call"
        @fees,@edges = Set.new,[]
        @outcomes[id] = catch(:stop) { attempt(id,traces.fetch(id,[]),reason) }
        next unless @outcomes[id]==:linked
        graph.rows[id] = @edges.uniq + model.graph.rows.fetch(id,[]).select { |e| e.kind==:gate }
        @fees.each do |token|
          graph.add(id,:gate,source: token)
          graph.add(token,:review,stop: :outside) unless prices.key?(token)
          prices[token] = :review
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
