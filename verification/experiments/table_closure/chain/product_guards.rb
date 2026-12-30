# frozen_string_literal: true

require_relative "product_method_types"

module Chain
  class ProductGuards < ProductHosts
    Guard = Data.define(:test,:local,:constants,:kind)
    attr_reader :seen, :narrowed, :linked, :checks

    def apply_guards(model,original,paths,index,group)
      @seen,@narrowed,@linked = Set.new,Set.new,Set.new
      @checks = {}
      @guards = {}.compare_by_identity
      @writes = {}
      defs.each do |key,bodies|
        next unless bodies.one?
        body = bodies.first
        @writes[key] = ResponseRoute.nodes(body).select do |n|
          n.type.to_s.match?(/local_variable_.*(write|target)/)
        end.group_by(&:name)
        visit(body.body,[])
      end
      apply_hosts(model,original,paths,index,group)
    end

    def priced(id)
      @current = id
      @guarded = false
      result = super
      return result unless Array === result
      return unless @guarded
      @linked << id
      result
    end

    def guard(test)
      return unless Prism::CallNode === test && !test.block && !test.safe_navigation?
      args = test.arguments&.arguments
      return unless args&.size == 1
      if test.name == :===
        local,constant = args.first,test.receiver
      elsif %i[is_a? kind_of? instance_of?].include?(test.name)
        local,constant = test.receiver,args.first
      else
        return
      end
      return unless Prism::LocalVariableReadNode === local && local.depth.zero?
      Guard.new(test,local,[constant],test.name)
    end

    # Record facts only along positive edges. A return from the
    # opposite arm can make the fact mandatory for the suffix.
    def visit(node,facts)
      case node
      when nil, Prism::DefNode, Prism::BlockNode, Prism::LambdaNode,
          Prism::ClassNode, Prism::ModuleNode, Prism::BeginNode
        return
      when Prism::StatementsNode
        node.body.each do |stmt|
          visit(stmt,facts)
          next unless Prism::IfNode === stmt || Prism::UnlessNode === stmt
          test = guard(stmt.predicate)
          next unless test
          opposite = Prism::IfNode === stmt ? stmt.subsequent : stmt.statements
          opposite = opposite.statements if Prism::ElseNode === opposite
          next unless Prism::StatementsNode === opposite && Prism::ReturnNode === opposite.body.last
          facts = facts + [test]
        end
      when Prism::IfNode, Prism::UnlessNode
        visit(node.predicate,facts)
        yes = facts + [guard(node.predicate)].compact
        if Prism::IfNode === node
          visit(node.statements,yes)
          visit(node.subsequent,facts)
        else
          visit(node.statements,facts)
          visit(node.else_clause,yes)
        end
      when Prism::AndNode
        visit(node.left,facts)
        visit(node.right,facts + [guard(node.left)].compact)
      when Prism::CaseNode
        local = node.predicate
        return unless Prism::LocalVariableReadNode === local && local.depth.zero?
        node.conditions.each do |arm|
          visit(arm.statements,facts + [Guard.new(arm,local,arm.conditions,:===)])
        end
        visit(node.else_clause,facts)
      when Prism::LocalVariableReadNode
        return unless node.depth.zero?
        @guards[node] = facts.reverse.find { |f| f.local.name == node.name }
      else
        node.compact_child_nodes.each { |child| visit(child,facts) }
      end
    end

    def values(node,key,host,flow)
      fact = @guards[node]
      return super unless fact
      @seen << @current
      @checks[@current] = :write
      writes = @writes.fetch(key,{}).fetch(node.name,[])
      return super unless writes.all? { |w| w.depth.zero? && w.location.end_offset <= fact.local.location.start_offset }
      @checks[@current] = :identity
      return super unless flow.values[node] && flow.values[node] == flow.values[fact.local]
      @checks[@current] = :constant
      bounds = fact.constants.map do |constant|
        return super unless Prism::ConstantReadNode === constant || Prism::ConstantPathNode === constant
        ref = seed(constant,key,receiver: true)
        return super unless ref&.start_with?("singleton(::")
        name = ref.delete_prefix("singleton(::").delete_suffix(")")
        return super unless @modules.dig(name,"class") && Graph.exact?("::#{name}")
        name
      end
      return super if bounds.empty?
      @checks[@current] = :primitive
      if fact.kind == :===
        return super unless bounds.all? { |name| lookup(name,true,"===") == ["Module",false,0] }
      else
        @checks[@current] = :incoming
        incoming = super
        @checks[@current] = :primitive
        return incoming unless incoming.all? do |type|
          owners(type).all? { |target| lookup(*target,fact.kind.to_s) == ["Kernel",false,0] }
        end
      end
      @checks[@current] = :verified
      fact.constants.each { |c| @fees << [:guard,c.location.start_offset] }
      @needs.merge(%i[positive_guard constant_identity reviewed_dispatch])
      @guarded = @used = true
      @narrowed << @current
      bounds.map { |name| "::#{name}" }.to_set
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
    before[-1] = prefix.apply_prefix(before.last,original,paths)
    outside = build.call(Chain::ProductOutside)
    before[-1] = outside.apply_outside(before.last,original,paths,index,inventory(product),root: root)
    trials[-1] = build.call(Chain::OutsideScreens).argument_groups(before.last,paths,index)
    method_types = build.call(Chain::ProductMethodTypes)
    before[-1] = method_types.apply_arguments(before.last,original,paths,index,trials.last[:arguments])
    guards = build.call(Chain::ProductGuards)
    after << guards.apply_guards(before.last,original,paths,index,trials.last[:receiver])
    p seen: guards.seen.size, checks: guards.checks.values.tally,
      narrowed: guards.narrowed.size, linked: guards.linked.size
  end
  old = Chain::ProductBaseline.measure(before)[1]
  witness = Chain::ProductBaseline.measure(after)
  p Chain::ProductBaseline.summary(after,witness: witness)
  p Chain::ProductShapes.next_bounds(after,trials,kinds: [:receiver])
  p gained: (witness[1].keys-old.keys).size, lost: (old.keys-witness[1].keys).size,
    guards: witness[1].values.count { |proof| proof.assumptions.include?(:positive_guard) }
end
