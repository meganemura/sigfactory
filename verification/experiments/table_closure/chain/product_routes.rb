# frozen_string_literal: true

require_relative "product_consensus"

module Chain
  class ProductRoutes < ProductUnion
    attr_reader :routes_seen

    def setup(tree,lines,rbs)
      @parents = {}.compare_by_identity
      ResponseRoute.nodes(tree).each do |node|
        node.compact_child_nodes.each { |child| @parents[child] = node }
      end
      super
    end

    def apply_routes(model,original,extra=[])
      @routes_seen = {}
      @supers = Hash.new { |h,k| h[k] = [] }
      defs.each do |key,bodies|
        bodies.each do |body|
          ResponseRoute.nodes(body).each do |node|
            if Prism::SuperNode === node || Prism::ForwardingSuperNode === node
              @supers[key.last] << [key,node]
            end
          end
        end
      end
      apply_union(model,original,extra)
    end

    def gate(key,node,kind)
      token = "dispatch:" + JSON.generate([method_id(key),kind,node.location.start_offset])
      @checks << Edge.new(:gate,token,nil,nil,[],nil)
    end

    # A literal name determines the message only if the forwarding
    # primitive itself is the original implementation on every host.
    def forward(call,key)
      owner = @contexts[call]
      throw :blocked,:scope unless owner && !@in_block.include?(call)
      throw :blocked,:dynamic if call.block || call.safe_navigation? || call.attribute_write?
      throw :blocked,:receiver unless !call.receiver || Prism::SelfNode === call.receiver
      name = owner.first.delete_prefix("::")
      throw :blocked,:owner unless @modules.dig(name,"class")
      expected = call.name == :__send__ ? "BasicObject" : "Kernel"
      (@descendants[name] | [name]).each do |klass|
        throw :blocked,:primitive unless lookup(klass,owner[1],call.name.to_s) == [expected,false,0]
      end
      gate(key,call,:forwarder)
      args = call.arguments.arguments.drop(1)
      if %i[method public_method].include?(call.name)
        outer = @parents[call]
        throw :blocked,:escape unless args.empty? && Prism::CallNode === outer &&
          outer.receiver.equal?(call) && outer.name == :call && !outer.safe_navigation? && !outer.block
        throw :blocked,:primitive unless lookup("Method",false,"call") == ["Method",false,0]
        gate(key,outer,:invoke)
        arguments = outer.arguments
      else
        arguments = call.arguments.copy(arguments: args) unless args.empty?
      end
      normalized = call.copy(name: key.last.to_sym,arguments: arguments)
      @contexts[normalized] = owner
      throw :blocked,:destination unless target_of(normalized,owner,key) == :here
      gate(key,call,:target)
      [:name,normalized]
    end

    def inherited(owner,node,key,params)
      throw :blocked,:super_scope if owner[1] || key[1]
      parent = @parents[node]
      until Prism::DefNode === parent
        throw :blocked,:super_scope unless parent && !%i[block_node lambda_node].include?(parent.type)
        parent = @parents[parent]
      end
      throw :blocked,:super_scope unless defs.fetch(owner).one? && defs[owner].first.equal?(parent)
      enter(owner)
      throw :blocked,:super_target unless super_result(node) == method_id(key)
      gate(key,node,:super)
      if Prism::ForwardingSuperNode === node
        from = parent.parameters&.compact_child_nodes || []
        to = params.compact_child_nodes
        throw :blocked,:super_shape unless from.size == to.size &&
          (from + to).all? { |p| Prism::RequiredParameterNode === p } &&
          from.none? { |p| @written.include?(p.name) }
        src = parameter_id(owner,from.fetch(to.index(@param)).name)
        throw :blocked,:outside unless @available.include?(src)
        @passed << Edge.new(:actual,src,nil,nil,%i[fixed_definitions all_calls argument_binding body_identity],nil)
        return
      end
      plain = Prism.parse("dispatch()").value.statements.body.first.copy(name: key.last.to_sym,arguments: node.arguments)
      @contexts[plain] = owner
      @verified_super << plain
      [:name,plain]
    end

    def possible_calls(key,params)
      calls = super
      supers = @supers[key.last].select do |owner,_|
        owner != key && @modules.dig(owner.first.delete_prefix("::"),"objects")&.include?(key.first.delete_prefix("::"))
      end
      @routes_seen[@id] = calls.map(&:first).tally.merge(super: supers.size)
      throw :blocked,:no_route unless supers.any? || calls.any? { |kind,_| !%i[name constructor].include?(kind) }
      throw :blocked,:computed if @sites.any? do |call|
        next false unless %i[send __send__ public_send method public_method].include?(call.name)
        arg = call.arguments&.arguments&.first
        next false if Prism::SymbolNode === arg || Prism::StringNode === arg
        context = @contexts[call]
        !context || call.receiver || @in_block.include?(call) ||
          context.first == key.first || @modules.dig(context.first.delete_prefix("::"),"objects")&.include?(key.first.delete_prefix("::"))
      end
      normalized = calls.map do |kind,call|
        case kind
        when :forward then forward(call,key)
        when :name,:constructor then [kind,call]
        else throw :blocked,kind
        end
      end
      normalized + supers.filter_map { |owner,node| inherited(owner,node,key,params) }
    end

    def has_call?(calls) = !@passed.empty? || super

    def anchor(calls,key)
      return [%i[body_identity receiver_ancestry],[]] unless @verified_super.empty? && @passed.empty?
      super
    end

    def replacement(id,edges,index)
      @id = id
      @param = @formal_index.fetch(id) { throw :blocked,:definition }.last
      @checks,@passed = [],[]
      @verified_super = Set.new
      out = super
      throw :blocked,:no_route if @checks.empty?
      (out + @passed + @checks).uniq.map do |edge|
        edge.kind == :actual ? edge.with(requires: edge.requires | %i[indirect_route reviewed_entry]) : edge
      end
    end
  end
end

module Chain
  module RouteScreens
    def self.groups(model,routes)
      indirect = routes.select do |_,types|
        types.any? { |kind,n| n.positive? && !%i[name constructor].include?(kind) }
      end.keys.to_set
      terminal = Set.new
      immediate = Set.new
      model.targets.each do |id|
        stops = model.graph.rows.fetch(id,[]).filter_map(&:stop)
        terminal << id if stops.include?(:call_result)
        immediate << id if !stops.empty? && (stops - ProductReverse::DIRECT).empty?
      end
      {indirect: indirect,terminal: terminal,immediate: immediate}
    end
  end
end
if $PROGRAM_NAME == __FILE__
  abort "supply ROOT LOOKUP SNAPSHOT GEMS PRODUCT PREVIOUS for each app" unless ARGV.size == 24
  inputs = ARGV.each_slice(6).to_a
  before,after,groups,trials = [],[],[],[]
  Chain::ProductGeneric.four(inputs) do |i,model,original,tree,table,late,lines,pins,facts,paths,index|
    build = lambda do |klass|
      scan = klass.new(table,late).setup(tree,lines,pins)
      scan.readers(table,late,facts.fetch("models"),pins)
      scan
    end
    root,_,_,_,product = inputs[i]
    previous = build.call(Chain::ProductDiagnostics).apply_diagnostics(model,original,product)
    actual = build.call(Chain::ProductActuals).apply_actuals(previous,original,product,root)
    scan = build.call(Chain::ProductGenerated).read_generated(product)
    before << scan.apply_external(actual,original,paths,index)
    union = build.call(Chain::ProductUnion)
    extra = Chain::ProductCallers.read(root).auxiliary_sites
    before[-1] = union.apply_union(before.last,original,extra)
    shapes = build.call(Chain::ProductShapes)
    groups << shapes.cohorts
    before[-1] = shapes.apply_shapes(before.last,original,extra)
    blocks = build.call(Chain::ProductBlocks)
    before[-1] = blocks.apply_blocks(before.last,original,groups.last[:blocks])
    fields = build.call(Chain::ProductFields)
    before[-1] = fields.apply_fields(before.last,original,groups.last[:fields])
    trials << fields.call_cohorts(before.last,paths,index)
    hosts = build.call(Chain::ProductHosts)
    before[-1] = hosts.apply_hosts(before.last,original,paths,index,trials.last[:hosts])
    inline = build.call(Chain::ProductInline)
    before[-1] = inline.apply_inline(before.last,original,paths,index,trials.last[:inline])
    candidates = fields.producer_cohorts(before.last,paths,index)
    gems = build.call(Chain::ProductGemBodies)
    before[-1] = gems.apply_gems(before.last,original,paths,index,candidates[:gem_body])
    scan = build.call(Chain::ProductConsumers)
    before[-1] = scan.apply_consumers(before.last)
    uses = build.call(Chain::ProductUses)
    before[-1] = uses.apply_uses(before.last,extra)
    copies = build.call(Chain::ProductCopies)
    before[-1] = copies.apply_copies(before.last,extra)
    scan = build.call(Chain::ProductConsensus)
    before[-1] = scan.apply_consensus(before.last,original,paths,index)
    routes = build.call(Chain::ProductRoutes)
    after << routes.apply_routes(before.last,original,extra)
    trials[-1] = Chain::RouteScreens.groups(after.last,routes.routes_seen)
    p batches: routes.batches, stops: routes.failures.values.tally,
      candidates: routes.routes_seen.values.flat_map { |h| h.select { |_,n| n.positive? }.keys }.tally
  end
  old = Chain::ProductBaseline.measure(before)[1]
  witness = Chain::ProductBaseline.measure(after)
  p Chain::ProductBaseline.summary(after,witness: witness)
  p Chain::ProductShapes.next_bounds(after,trials,kinds: %i[indirect terminal immediate])
  p gained: (witness[1].keys-old.keys).size, lost: (old.keys-witness[1].keys).size,
    indirect: witness[1].values.count { |proof| proof.assumptions.include?(:indirect_route) }
end
