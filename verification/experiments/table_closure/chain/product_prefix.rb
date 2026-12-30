# frozen_string_literal: true

require_relative "product_routes"

module Chain
  class ProductPrefix < ProductHosts
    attr_reader :depths, :origins, :completed

    def apply_prefix(model,original,paths)
      @depths = Hash.new(0)
      @origins = Hash.new { |h,k| h[k] = Set.new }
      @completed = Set.new
      group = model.targets.select { |id| model.graph.rows.fetch(id,[]).any? { |e| e.stop == :call_result } }
      apply_hosts(model,original,paths,{},group)
    end

    def priced(id)
      @current = id
      @prefix = false
      @generic = nil
      result = super
      return result unless Array === result
      return unless @prefix
      @completed << id
      result
    end

    # Check receiver identity on each step. A local copy is valid
    # only if all reaching definitions lead back to the expected node.
    def path(site,id,index)
      request,key,offset,positions = site
      root = @roots[[offset,request[2]]]
      calls = positions.map { |pos| @calls[pos] }
      return unless root && !calls.empty? && calls.all? && calls.map { |c| c.name.to_s } == request.last
      body = defs.fetch(key,[])
      return unless body.one?
      flow = @slices[key] ||= ExitSlice.analyze(body.first)
      unless flow
        @screen[id] = :scope
        return
      end
      expected = root
      calls.each do |call|
        recv = call.receiver
        unless recv.equal?(expected)
          leaves = flow.values[recv]
          unless Prism::LocalVariableReadNode === recv && leaves && leaves.size == 1 && leaves.first.equal?(expected)
            @screen[id] = :receiver_alignment
            return
          end
        end
        expected = call
      end
      @resolved = Set.new
      answer = reverse(calls.last,key,id)
      @depths[id] = [@depths[id],@resolved.size].max
      answer
    end

    def send_values(call,key,host,flow,last)
      previous = @final
      @final = last
      previous_generic = @generic
      @generic = Hash.new { |h,k| h[k] = Set.new }
      result = super
      unless last
        @prefix = @used = true
        @needs << :verified_prefix
        @resolved << dispatch_position(call,key)
      end
      result
    ensure
      @generic = previous_generic
      @final = previous
    end

    def members(type)
      if RBS::Types::ClassInstance === type && !type.args.empty?
        throw :unknown unless type.free_variables.empty? && type.name.to_s.start_with?("::")
        throw :unknown unless ProductBaseline.category([:typed,type.to_s]) == :product
        throw :unknown unless @modules.dig(type.name.to_s.delete_prefix("::"),"class")
        return [type.to_s]
      end
      super
    end

    # Keep instantiations apart even when their erased lookup key agrees.
    # Substitution on a different runtime class would need a separate
    # mapping for its type parameters.
    def owners(type)
      bare = type.split("[",2).first
      super(bare).each do |host|
        label = host_type(host)
        @generic[label] << (bare == label ? type : label)
      end
    end

    def substituted(entry,call,type)
      choices = @generic.fetch(type,[])
      return unless choices.any? { |t| t.include?("[") }
      owner,eigen,info = entry
      return unless info == 0 && @rbs && choices.all? { |t| t.include?("[") }
      args,keywords = contract_arguments(call)
      return unless args
      actual = args.map { |arg| LITERALS[arg.type] }
      values,signatures = Set.new,[]
      choices.each do |bound|
        result = @rbs.generic_result(owner,eigen,call.name.to_s,bound,actual,keywords,false)
        return unless result
        expanded = catch(:unknown) { result.first.flat_map { |t| members(t) } }
        return unless expanded && !expanded.empty?
        values.merge(expanded)
        signatures |= result.last
      end
      return if @final && !values.all? { |v| Graph.exact?(v) }
      @origins[@current] << :substitution
      @needs << :class_substitution
      [:rbs,values,signatures]
    end

    def result_for(entry,call,type)
      concrete = substituted(entry,call,type)
      return concrete if concrete
      return super if @final
      owner,eigen,info = entry
      args,keywords = contract_arguments(call)
      return unless args
      actual = args.map { |arg| LITERALS[arg.type] }
      name = call.name.to_s
      if info == 0 && name == "new" && type.start_with?("singleton(") && [owner,eigen] == ["Class",false]
        @needs << :ordinary_new
        @origins[@current] << :constructor
        return [:constructor,Set[type.delete_prefix("singleton(").delete_suffix(")")],[]]
      end
      if info == 0 && @rbs
        answer = @rbs.resolve(owner,eigen,name,args.size,actual,receiver: type,keywords: keywords,intermediate: :dispatch)
      elsif Array === info && info.first.to_s.start_with?("/runbox/gems/") && @rbs
        answer = @rbs.gem_contract(info.first,owner,eigen,name,actual: actual,receiver: type,
          keywords: keywords,intermediate: :dispatch)
      else
        return super
      end
      return unless Array === answer && Set === answer.first && !answer.first.empty?
      @origins[@current] << :rbs
      [:rbs,*answer]
    rescue RBS::BaseError
      nil
    end

    def source_values(entry,call,target,result,key,host,flow,last)
      unless last
        @origins[@current] << (@known.key?(result) ? :bound : :body)
      end
      super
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
    before[-1] = routes.apply_routes(before.last,original,extra)
    prefix = build.call(Chain::ProductPrefix)
    after << prefix.apply_prefix(before.last,original,paths)
    p batches: prefix.batches, prefix_counts: prefix.depths.values.tally,
      origins: prefix.origins.values.flat_map(&:to_a).tally, stops: prefix.screen.values.tally
    trials[-1] = Chain::RouteScreens.groups(after.last,routes.routes_seen)
  end
  old = Chain::ProductBaseline.measure(before)[1]
  witness = Chain::ProductBaseline.measure(after)
  p Chain::ProductBaseline.summary(after,witness: witness)
  p Chain::ProductShapes.next_bounds(after,trials,kinds: %i[terminal immediate])
  p gained: (witness[1].keys-old.keys).size, lost: (old.keys-witness[1].keys).size,
    prefix: witness[1].values.count { |proof| proof.assumptions.include?(:verified_prefix) }
end
