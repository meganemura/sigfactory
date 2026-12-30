# frozen_string_literal: true

require_relative "product_uses"

module Chain
  class ProductCopies < ProductUses
    attr_reader :followed

    def apply_copies(model,extra=[])
      @followed = Set.new
      group = UseScreens.groups(model).fetch(:expressions)
      apply_uses(model,extra,pattern: group)
    end

    def consumer_needs(id)
      needs = id.start_with?("p:") ? %i[product_consumer total_identity entry_coverage] : super
      needs + %i[local_copy no_hidden_write]
    end

    def consumers(id)
      @current = id
      @steps = 0
      result = id.start_with?("p:") ? input_consumers(id) : super
      throw :reject,:no_copy unless @followed.include?(id)
      result
    end

    # Continue after a statement, including the suffix outside an
    # already selected branch. Never evaluate the predicate again.
    def suffix(node)
      rest = []
      loop do
        statements = @parents[node]
        throw :reject,:context unless Prism::StatementsNode === statements
        i = statements.body.index(node) || throw(:reject,:context)
        rest.concat(statements.body.drop(i+1))
        owner = @parents[statements]
        return rest if Prism::DefNode === owner && owner.body.equal?(statements)
        owner = @parents[owner] if Prism::ElseNode === owner
        throw :reject,:context unless Prism::IfNode === owner || Prism::UnlessNode === owner
        node = owner
        node = @parents[node] while Prism::IfNode === @parents[node] && @parents[node].subsequent.equal?(node)
      end
    end

    def transfer(node,caller)
      parent = @parents[node]
      return super unless Prism::LocalVariableWriteNode === parent && parent.value.equal?(node)
      throw :reject,:scope unless scope(node) == caller
      names = Set.new
      while Prism::LocalVariableWriteNode === parent && parent.value.equal?(node)
        throw :reject,:capture unless parent.depth.zero?
        names << parent.name
        node = parent
        parent = @parents[node]
      end
      return super(node,caller) unless Prism::StatementsNode === parent
      rest = suffix(node)
      return super(node,caller) if rest.empty?
      @followed << @current
      # A receiver read after this point may have been reassigned in
      # the prefix. Do not rely on its entry type.
      writes = ResponseRoute.nodes(defs.fetch(caller).first).filter_map do |n|
        n.name if n.type.to_s.match?(/local_variable_.*(write|target)/)
      end.to_set
      trace(rest,caller,names,writes)
    end

    def copy_source?(node,names)
      copied = super
      @followed << @current if copied && !names.include?(node.name)
      copied
    end

    # After a source has returned, even a plain store can raise on
    # a frozen object before the consumer sees the copied value.
    def allow_store? = false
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
    after << copies.apply_copies(before.last,extra)
    p rows: copies.outcomes.size, followed: copies.followed.size,
      stops: copies.followed.map { |id| copies.outcomes.fetch(id) }.grep(Symbol).tally
  end
  old = Chain::ProductBaseline.measure(before)[1]
  witness = Chain::ProductBaseline.measure(after)
  p Chain::ProductBaseline.summary(after,witness: witness)
  p Chain::ProductCapacity.next_bounds(after)
  p gained: (witness[1].keys-old.keys).size, lost: (old.keys-witness[1].keys).size,
    copies: witness[1].values.count { |proof| proof.assumptions.include?(:local_copy) }
end
