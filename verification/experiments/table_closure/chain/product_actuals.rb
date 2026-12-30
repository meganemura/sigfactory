# frozen_string_literal: true

require_relative "product_diagnostics"

module Chain
  # A reported location is an anchor, never the complete list of calls.
  class ProductActuals < ProductDiagnostics
    def apply_actuals(model,original,product,root)
      data = Slots.without_db(JSON.parse(File.read(File.join(product,".sigfactory/results.json"))),product)
      rows = Slots.slots(data).to_h { |s| [Slots.id(s),s.reason] }
      targets = DiagnosticCapacity.index(model,product).select { |_,kind| kind == :argument }
      extra = ProductCallers.read(root).auxiliary_sites
      # A second parse has different node identities. Match only our own
      # tree for positive evidence. Auxiliary sites can only veto a proof.
      prepare_actuals(extra)
      apply_hints(model,original,rows.slice(*targets.keys),data.fetch("library",[]))
    end

    def prepare_actuals(extra = [])
      @formal_index = {}
      @contexts = {}.compare_by_identity
      @in_block = Set.new
      defs.each do |key,bodies|
        next unless bodies.one?
        body = bodies.first
        params = body.parameters
        params&.compact_child_nodes&.each do |param|
          next unless param.respond_to?(:name) && param.name
          @formal_index[parameter_id(key,param.name)] = [key,params,param]
        end
        walk = lambda do |node,inside|
          next if node != body && %i[def_node lambda_node class_node module_node singleton_class_node].include?(node.type)
          if Prism::CallNode === node
            @contexts[node] = key
            @in_block << node if inside
          end
          node.compact_child_nodes.each { |child| walk.call(child,inside || Prism::BlockNode === node) }
        end
        walk.call(body,false)
      end
      @extra = extra
      @routes = {}
      @by_position = @calls.values.group_by { |node| position(node) }
    end

    def routes(key,params)
      @routes[key] ||= begin
        calls = @calls.values.filter_map do |call|
          route = IndirectTuples.candidate(key,call)
          route ||= EntryRoutes.route(key,call,params,false)
          [route,call] if route
        end
        blocked = @extra.any? { |s| EntryRoutes.route(key,s.node,params,s.view) }
        [calls,blocked]
      end
    end

    def target_of(call,owner,key)
      @dependencies,@needs,@signatures = Set.new,Set[:fixed_definitions,:receiver_ancestry],[]
      recv = call.receiver
      return :here if constructor?(call,key,owner)
      throw :blocked,:dynamic if call.attribute_write? || call.safe_navigation? || call.block
      types = catch(:unknown) do
        if !recv || Prism::SelfNode === recv
          throw :unknown unless @modules.dig(owner.first.delete_prefix("::"),"class")
          Set[owner[1] ? "singleton(#{owner.first})" : owner.first]
        elsif Prism::ConstantReadNode === recv || Prism::ConstantPathNode === recv
          Set[seed(recv,owner,receiver: true) || throw(:unknown)]
        else
          receiver_values(recv)
        end
      end
      throw :blocked,:receiver unless types && !types.empty?
      destinations = types.flat_map do |type|
        raw = type.split("[",2).first
        singleton = raw.start_with?("singleton(")
        name = raw.delete_prefix("singleton(").delete_suffix(")").delete_prefix("::")
        throw :blocked,:receiver unless @modules.dig(name,"class")
        exact = singleton && (Prism::ConstantReadNode === recv || Prism::ConstantPathNode === recv)
        (exact ? [name] : (@descendants[name] | [name])).map do |klass|
          t = singleton ? "singleton(::#{klass})" : "::#{klass}"
          dest, = indexed_target(t,call,@locations)
          dest || throw(:blocked,:destination)
        end
      end
      return :elsewhere unless destinations.include?(key)
      throw :blocked,:ambiguous unless destinations.uniq.one?
      :here
    end

    def replacement(id,edges,_index)
      key,params,param = @formal_index.fetch(id) { throw :blocked,:definition }
      loc = @hints[id].match(/value passed at (\S+):(\d+) is untyped/)
      throw :blocked,:location unless loc
      pos = [loc[1].delete_prefix("./"),loc[2].to_i]
      anchor = @by_position.fetch(pos,[]).select { |n| IndirectTuples.candidate(key,n) }
      throw :blocked,:location unless anchor.one?
      @matched[id] = :position
      throw :blocked,:aggregate if [params.rest,params.keyword_rest,params.block].include?(param)
      calls,blocked = routes(key,params)
      throw :blocked,:outside if blocked
      out = (@original.rows.fetch(id,[]) + edges).select { |e| e.kind == :gate }.uniq
      throw :blocked,:fee unless out.all? { |e| @reviews.include?(e.source) }
      confirmed = false
      calls.each_with_index do |(kind,call),i|
        throw :blocked,:indirect unless %i[name constructor].include?(kind)
        caller = @contexts[call] || throw(:blocked,:scope)
        captured = @in_block.include?(call)
        if captured
          # A block may rebind self. Use only an explicit lexical constant
          # or a verified capture, never an implicit send on block self.
          recv = call.receiver
          throw :blocked,:block_self unless Prism::ConstantReadNode === recv ||
            Prism::ConstantPathNode === recv || Prism::LocalVariableReadNode === recv
        end
        flow = enter(caller)
        if captured && Prism::LocalVariableReadNode === call.receiver
          roots = flow.values[call.receiver]
          throw :blocked,:block_receiver unless roots && roots.one? && ExitSlice::Param === roots.first
        end
        anchored = call.equal?(anchor.first)
        call = call.copy(block: nil) if Prism::BlockNode === call.block
        status = target_of(call,caller,key)
        @dependencies.each { |d| out << Edge.new(:receiver_evidence,d,nil,nil,@needs.to_a,nil) }
        next if status == :elsewhere
        mapped = nominal_bindings(params,call)
        throw :blocked,:binding unless Hash === mapped
        mode,expr = mapped[param.name]
        throw :blocked,:shape unless expr && %i[actual default].include?(mode)
        confirmed = true if anchored
        if mode == :default
          enter(key)
          throw :blocked,:default unless ProductCallers::TYPES.key?(expr.type)
          leaves = Set[expr]
        else
          leaves = flow.values[expr]
          if captured
            leaves = Set[expr] if ProductCallers::TYPES.key?(expr.type)
            throw :blocked,:block_argument unless leaves && leaves.all? { |v|
              ExitSlice::Param === v || (Prism::Node === v && ProductCallers::TYPES.key?(v.type))
            }
          end
        end
        req = @needs.to_a | %i[all_calls argument_binding reviewed_entry lexical_self]
        req |= %i[ordinary_new constant_identity] if kind == :constructor
        @endpoint = expr
        out.concat(records(Edge.new(:pass,nil,nil,nil,req,nil),leaves))
        if leaves.any? { |leaf| Prism::CallNode === leaf }
          out << Edge.new(:gate,"dispatch:" + JSON.generate([id,"actual",i]),nil,nil,[],nil)
        end
      end
      throw :blocked,:unconfirmed unless confirmed
      out << Edge.new(:gate,"dispatch:" + JSON.generate([method_id(key),"coverage"]),nil,nil,[],nil)
      out.uniq
    end
  end
end
if $PROGRAM_NAME == __FILE__
  abort "supply ROOT LOOKUP SNAPSHOT GEMS PRODUCT PREVIOUS for each app" unless ARGV.size == 24
  inputs = ARGV.each_slice(6).to_a
  before,after = [],[]
  Chain::ProductGeneric.four(inputs) do |i,model,original,tree,table,late,lines,pins,facts|
    scan = Chain::ProductDiagnostics.new(table,late).setup(tree,lines,pins)
    scan.readers(table,late,facts.fetch("models"),pins)
    before << scan.apply_diagnostics(model,original,inputs[i][4])
    scan = Chain::ProductActuals.new(table,late).setup(tree,lines,pins)
    scan.readers(table,late,facts.fetch("models"),pins)
    after << scan.apply_actuals(before.last,original,inputs[i][4],inputs[i][0])
    p matched: scan.matched.size, added: scan.added.size, stops: scan.failures.values.tally
  end
  old = Chain::ProductBaseline.measure(before)[1]
  witness = Chain::ProductBaseline.measure(after)
  p Chain::ProductBaseline.summary(after,witness: witness)
  p gained: (witness[1].keys-old.keys).size, lost: (old.keys-witness[1].keys).size,
    library: witness[1].values.count { |proof| proof.assumptions.include?(:product_library) }
end
