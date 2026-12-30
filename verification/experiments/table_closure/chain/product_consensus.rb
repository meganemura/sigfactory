# frozen_string_literal: true

require_relative "product_copies"

module Chain
  # Keep the whole implementation family, including unrelated concrete
  # hosts of a nominal module. A name alone never closes a receiver set.
  class ProductConsensus < ProductInline
    attr_reader :widths, :modules_used, :families, :by_name

    def apply_consensus(model,original,paths,index)
      @widths = Hash.new(0)
      @modules_used = Set.new
      @families = Set.new
      @by_name = Hash.new(0)
      apply_inline(model,original,paths,index,model.targets)
    end

    def members(type)
      if RBS::Types::ClassInstance === type
        name = type.name.to_s
        owner = name.delete_prefix("::")
        if name.start_with?("::") && @modules.dig(owner,"class") == false &&
            Graph.exact?(name) && !@hosts[owner].empty?
          @modules_used << @current
          return [name]
        end
      end
      super
    end

    def owners(type)
      owner = type.delete_prefix("::")
      return super unless @modules.dig(owner,"class") == false
      hosts = @hosts[owner]
      throw :stop,:unknown if hosts.empty?
      @needs << :module_coverage
      hosts.to_a
    end

    def priced(id)
      @implementations = Hash.new { |h,k| h[k] = Set.new }
      result = super
      return result unless Array === result
      return unless @implementations.values.any? { |entries| entries.size > 1 }
      @families << id
      result
    end

    # Distinguish a syntactic name match from a family with a known
    # receiver. Count the whole family before the first contract fails.
    def send_values(call,key,host,flow,last)
      @by_name[@current] = [@by_name[@current],@index.fetch(call.name.to_s,[]).size].max
      super
    end

    def check_family(call,targets)
      entries = @implementations[dispatch_position(call,nil)]
      targets.compact.each do |target|
        entry = lookup(*target,call.name.to_s)
        throw :stop,:lookup unless @index.fetch(call.name.to_s,[]).include?(entry)
        entries << entry
      end
      @widths[@current] = [@widths[@current],entries.size].max
    end

    def result_for(entry,call,type)
      @used = @inlined = true
      @needs << :implementation_union
      super
    end

    # Use any proved intermediate bound, otherwise specialize the
    # body at its actual arguments. At the terminal position retain
    # a dependency on each available application result separately.
    def source_values(entry,call,target,result,key,host,flow,last)
      @needs << :body_identity
      if last && @available.include?(result)
        @links << result
        Set.new
      elsif !last && @known.key?(result)
        known(result)
      else
        super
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
    before[-1] = uses.apply_uses(before.last,extra)
    copies = build.call(Chain::ProductCopies)
    before[-1] = copies.apply_copies(before.last,extra)
    scan = build.call(Chain::ProductConsensus)
    after << scan.apply_consensus(before.last,original,paths,index)
    p matched_names: scan.by_name.values.count { |n| n > 1 },
      widths: scan.widths.values.tally, modules: scan.modules_used.size,
      complete: scan.families.size, stops: scan.screen.values.tally
  end
  old = Chain::ProductBaseline.measure(before)[1]
  witness = Chain::ProductBaseline.measure(after)
  p Chain::ProductBaseline.summary(after,witness: witness)
  p Chain::ProductCapacity.next_bounds(after)
  p gained: (witness[1].keys-old.keys).size, lost: (old.keys-witness[1].keys).size,
    families: witness[1].values.count { |proof| proof.assumptions.include?(:implementation_union) }
end
