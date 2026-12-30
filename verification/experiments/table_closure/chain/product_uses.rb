# frozen_string_literal: true

require_relative "product_consumers"

module Chain
  class ProductUses < ProductConsumers
    def setup(tree,lines,rbs)
      @parents = {}.compare_by_identity
      @writes = Hash.new { |h,k| h[k] = [] }
      ResponseRoute.nodes(tree).each do |node|
        node.compact_child_nodes.each { |child| @parents[child] = node }
        if node.type.to_s.match?(/instance_variable_.*(write|target)/)
          @writes[node.name.to_s] << node
        end
      end
      super
    end

    def apply_uses(model,extra=[],pattern: /^[mv]:/)
      @keys = defs.keys.to_h { |key| [method_id(key),key] }
      @bodies = {}.compare_by_identity
      defs.each { |key,ds| @bodies[ds.first] = key if ds.one? }
      @sites = @calls.values + extra.map(&:node)
      copy = apply_consumers(model,pattern: pattern)
      @outcomes.each do |id,result|
        next unless id.start_with?("v:") && Array === result
        copy.graph.add(id,:initial,literal: "nil")
      end
      copy
    end

    def consumer_needs(id)
      %i[output_consumer total_identity fixed_definitions] +
        (id.start_with?("v:") ? %i[all_stores field_identity before_first_write] : %i[all_calls body_identity])
    end

    def consumers(id)
      return stores(id) if id.start_with?("v:")
      key = @keys.fetch(id) { throw :reject,:definition }
      bodies = defs.fetch(key)
      throw :reject,:definition unless bodies.one?
      uses = @sites.filter_map do |call|
        kind = IndirectTuples.candidate(key,call) || EntryRoutes.route(key,call,bodies.first.parameters,false)
        next unless kind
        throw :reject,:indirect unless kind == :name
        call
      end
      throw :reject,:absent if uses.empty?
      uses.flat_map do |call|
        caller = @contexts[call]
        throw :reject,:scope unless caller && !@in_block.include?(call)
        throw :reject,:dynamic if call.block || call.safe_navigation? || call.attribute_write? ||
          Requirements::REFLECTION.include?(call.name) || call.name == :method_missing
        dispatch(call,caller).each { |dest,_| throw :reject,:different unless dest == key }
        sources = transfer(call,caller)
        sources + [[sources.first.first,call.location.start_offset]]
      end.uniq
    end

    def dispatch(call,caller)
      throw :reject,:receiver unless !call.receiver || Prism::SelfNode === call.receiver
      owner = caller.first.delete_prefix("::")
      throw :reject,:host unless @modules.dig(owner,"class")
      (@descendants[owner] | [owner]).map do |klass|
        type = caller[1] ? "singleton(::#{klass})" : "::#{klass}"
        indexed_target(type,call,@locations) || throw(:reject,:dispatch)
      end
    end

    # Only values immediately consumed on normal completion qualify.
    # Reject deferred contexts, rescue and ensure before walking out.
    def scope(node)
      while (node = @parents[node])
        return @bodies[node] if Prism::DefNode === node
        throw :reject,:scope if %i[block_node lambda_node begin_node rescue_modifier_node
          class_node module_node singleton_class_node].include?(node.type)
      end
      nil
    end

    def transfer(node,caller)
      throw :reject,:scope unless scope(node) == caller
      parent = @parents[node]
      case parent
      when Prism::StatementsNode
        throw :reject,:discard unless parent.body.last.equal?(node)
        owner = @parents[parent]
        return sink(method_id(caller)) if Prism::DefNode === owner && owner.body.equal?(parent)
        return transfer(owner,caller) if Prism::IfNode === owner || Prism::UnlessNode === owner
        if Prism::ElseNode === owner
          branch = @parents[owner]
          return transfer(branch,caller) if Prism::IfNode === branch || Prism::UnlessNode === branch
        end
      when Prism::ArgumentsNode
        outer = @parents[parent]
        if Prism::ReturnNode === outer && parent.arguments.one?
          return sink(method_id(caller))
        end
        if Prism::CallNode === outer && !outer.block && !outer.safe_navigation? &&
            !outer.attribute_write? && !Requirements::REFLECTION.include?(outer.name) &&
            outer.name != :method_missing && parent.arguments.all? { |arg| arg.equal?(node) || SIMPLE.include?(arg.type) }
          return dispatch(outer,caller).map do |dest,map|
            pair = map.find { |_,(mode,expr)| mode == :actual && expr.equal?(node) }
            throw :reject,:binding unless pair
            src = parameter_id(dest,pair.first)
            formal = @formal_index[src]
            throw :reject,:binding unless formal && SCALAR.include?(formal.last.type)
            sink(src,outer.location.start_offset).first
          end
        end
      when Prism::InstanceVariableWriteNode
        # A frozen destination can reject even a normally returned value.
        throw :reject,:store
      when Prism::LocalVariableWriteNode
        return transfer(parent,caller)
      end
      throw :reject,:transform
    end

    def stores(id)
      owner,name = id.delete_prefix("v:").split("@",2)
      throw :reject,:host unless name && @modules.dig(owner.delete_prefix("::"),"class")
      hosts = @descendants.fetch(owner.delete_prefix("::"),[])
      throw :reject,:host if hosts.empty?
      family = hosts.flat_map { |h| @modules.fetch(h).fetch("objects") }.map { |o| "::#{o}" }.to_set
      throw :reject,:dynamic if family.intersect?(@dynamic.to_set) || @writers.include?(name)
      throw :reject,:dynamic if defs.any? do |key,bodies|
        family.include?(key.first) && bodies.any? do |body|
          ResponseRoute.nodes(body).grep(Prism::CallNode).any? { |c| %i[instance_exec module_eval].include?(c.name) }
        end
      end
      uses = @writes["@#{name}"].flat_map do |write|
        key = scope(write) || throw(:reject,:scope)
        next [] unless family.include?(key.first)
        throw :reject,:write if key[1] || !(Prism::InstanceVariableWriteNode === write)
        results = transfer(write,key)
        throw :reject,:store if results.any?(&:last)
        results
      end
      throw :reject,:absent if uses.empty?
      uses.uniq
    end
  end
end

module Chain
  module UseScreens
    EXPRESSIONS = ProductReverse::DIRECT + %i[complex_store expression control_flow memoization local_binding]

    def self.groups(model)
      {calls: Set.new, expressions: Set.new}.tap do |groups|
        model.targets.each do |id|
          stops = model.graph.rows.fetch(id,[]).filter_map(&:stop)
          groups[:calls] << id if stops.include?(:call_result)
          groups[:expressions] << id if stops.intersect?(EXPRESSIONS)
        end
      end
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
    after << uses.apply_uses(before.last,extra)
    p uses.outcomes.values.map { |v| Array === v ? :linked : v }.tally
    trials[-1] = Chain::UseScreens.groups(after.last)
  end
  old = Chain::ProductBaseline.measure(before)[1]
  witness = Chain::ProductBaseline.measure(after)
  p Chain::ProductBaseline.summary(after,witness: witness)
  p Chain::ProductShapes.next_bounds(after,trials,kinds: %i[calls expressions])
  p gained: (witness[1].keys-old.keys).size, lost: (old.keys-witness[1].keys).size,
    uses: witness[1].values.count { |proof| proof.assumptions.include?(:output_consumer) }
end
