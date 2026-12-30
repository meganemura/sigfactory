# frozen_string_literal: true

require_relative "product_gem_bodies"

module Chain
  # A product type bounds the values accepted at its own location.
  # Transfer it backwards only across a total identity prefix.
  class ProductConsumers < ProductActuals
    attr_reader :outcomes
    SIMPLE = %i[nil_node true_node false_node string_node symbol_node integer_node
      float_node self_node local_variable_read_node].freeze
    SCALAR = %i[required_parameter_node optional_parameter_node
      required_keyword_parameter_node optional_keyword_parameter_node].freeze

    def apply_consumers(model,pattern: /^p:/)
      prepare_actuals
      @model = model
      @outcomes = {}
      graph = Graph.new
      graph.rows.merge!(model.graph.rows)
      prices = model.prices.dup
      model.targets.grep(pattern).each do |id|
        next if model.missing.include?(id) || !model.requirements.fetch(id).empty?
        rows = graph.rows.fetch(id,[])
        next unless consumer_candidate?(rows)
        @receivers = Set.new
        result = catch(:reject) { consumers(id) }
        if Symbol === result
          @outcomes[id] = result
          next
        end
        @outcomes[id] = result
        needs = consumer_needs(id)
        needs += %i[fixed_definitions reviewed_dispatch host_coverage] if result.any?(&:last)
        edges = rows.select { |e| e.kind == :gate && e.source }
        @receivers.each { |src| edges << Edge.new(:receiver_evidence,src,nil,nil,needs,nil) }
        result.map(&:first).uniq.each { |src| edges << Edge.new(:consumer,src,nil,nil,needs,nil) }
        # One review for entry coverage and one for each distinct call.
        ([:entry] + result.filter_map(&:last).uniq).each do |pos|
          token = "review:consumer:" + JSON.generate([id,pos])
          prices[token] = :review
          graph.add(token,:review,stop: :outside)
          edges << Edge.new(:gate,token,nil,nil,[],nil)
        end
        graph.rows[id] = edges
      end
      copy = model.dup
      copy.instance_variable_set(:@graph,graph)
      copy.instance_variable_set(:@prices,prices)
      copy.instance_variable_set(:@requirements,nil)
      copy
    end

    def consumer_needs(_id) = %i[product_consumer total_identity entry_coverage]

    def consumers(id)
      input_consumers(id)
    end

    def input_consumers(id)
      key,params,param = @formal_index.fetch(id) { throw :reject,:definition }
      throw :reject,:aggregate unless SCALAR.include?(param.type)
      params.compact_child_nodes.each do |p|
        throw :reject,:binding unless SCALAR.include?(p.type)
        throw :reject,:default if p.respond_to?(:value) && !SIMPLE.include?(p.value.type)
      end
      body = defs.fetch(key).first.body
      throw :reject,:scope unless Prism::StatementsNode === body
      @steps = 0
      trace(body.body,key,Set[param.name],Set.new)
    end

    def same?(expr,names)
      Prism::LocalVariableReadNode === expr && expr.depth.zero? && names.include?(expr.name)
    end

    def copy_source?(node,names) = same?(node.value,names)

    def allow_store? = true
    def consumer_candidate?(rows) = rows.any?(&:stop)
    def store_bound?(src) = @model.seeds.key?(src)

    def trace(nodes,key,names,writes)
      nodes.each_with_index do |node,i|
        @steps += 1
        throw :reject,:limit if @steps > 1024
        tail = i == nodes.size - 1
        case node
        when Prism::IfNode, Prism::UnlessNode
          throw :reject,:predicate unless SIMPLE.include?(node.predicate.type)
          other = Prism::IfNode === node ? node.subsequent : node.else_clause
          arms = [node.statements&.body || [], Prism::IfNode === other ? [other] : (other&.statements&.body || [])]
          return arms.flat_map { |arm| trace(arm + nodes.drop(i+1),key,names.dup,writes.dup) }.uniq
        when Prism::ReturnNode
          args = node.arguments&.arguments
          throw :reject,:return unless args&.size == 1 && same?(args.first,names)
          return sink(method_id(key))
        when Prism::LocalVariableWriteNode
          throw :reject,:write unless SIMPLE.include?(node.value.type)
          writes << node.name
          copy_source?(node,names) ? names.add(node.name) : names.delete(node.name)
          return sink(method_id(key)) if tail && names.include?(node.name)
        when Prism::InstanceVariableWriteNode
          throw :reject,:store unless allow_store? && same?(node.value,names) && !key[1]
          src = field(key,node.name)
          return sink(src) if store_bound?(src) && @modules.dig(key.first.delete_prefix("::"),"class")
          return sink(method_id(key)) if tail
          throw :reject,:store
        when Prism::CallNode
          return argument_sink(node,key,names,writes)
        else
          throw :reject,:effect unless SIMPLE.include?(node.type)
          return sink(method_id(key)) if tail && same?(node,names)
        end
      end
      throw :reject,:discard
    end

    def sink(src,pos=nil)
      throw :reject,:untyped unless @model.seeds.key?(src)
      [[src,pos]]
    end

    def receiver_classes(recv,key,writes)
      if !recv || Prism::SelfNode === recv
        owner = key.first.delete_prefix("::")
        throw :reject,:owner unless @modules.dig(owner,"class")
        return [owner,key[1]]
      end
      throw :reject,:receiver unless Prism::LocalVariableReadNode === recv &&
        recv.depth.zero? && !writes.include?(recv.name)
      id = parameter_id(key,recv.name)
      type = @model.seeds[id]
      throw :reject,:receiver unless type && Graph.exact?(type) && type.start_with?("::")
      owner = type.delete_prefix("::")
      throw :reject,:owner unless @modules.dig(owner,"class")
      @receivers << id
      [owner,false]
    end

    def argument_sink(call,key,names,writes)
      owner,eigen = receiver_classes(call.receiver,key,writes)
      throw :reject,:dynamic if call.block || call.safe_navigation? || call.attribute_write? ||
        Requirements::REFLECTION.include?(call.name) || call.name == :method_missing
      args = call.arguments&.arguments || []
      args.each do |arg|
        next if SIMPLE.include?(arg.type)
        throw :reject,:argument unless Prism::KeywordHashNode === arg && arg.elements.all? do |pair|
          Prism::AssocNode === pair && Prism::SymbolNode === pair.key && SIMPLE.include?(pair.value.type)
        end
      end
      (@descendants[owner] | [owner]).map do |klass|
        type = eigen ? "singleton(::#{klass})" : "::#{klass}"
        dest,map = indexed_target(type,call,@locations)
        throw :reject,:dispatch unless dest
        param = map.find { |_,(mode,expr)| mode == :actual && same?(expr,names) }
        throw :reject,:discard unless param
        src = parameter_id(dest,param.first)
        formal = @formal_index[src]
        throw :reject,:aggregate unless formal && SCALAR.include?(formal.last.type)
        sink(src,call.location.start_offset).first
      end.uniq
    end
  end
end

module Chain
  module ConsumerScreens
    def self.groups(model)
      {outputs: model.targets.grep(/^[mv]:/).to_set,
       stores: model.targets.grep(/^v:/).to_set}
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
    after << scan.apply_consumers(before.last)
    p scan.outcomes.values.map { |v| Array === v ? :linked : v }.tally
    trials[-1] = Chain::ConsumerScreens.groups(after.last)
  end
  old = Chain::ProductBaseline.measure(before)[1]
  witness = Chain::ProductBaseline.measure(after)
  p Chain::ProductBaseline.summary(after,witness: witness)
  p Chain::ProductShapes.next_bounds(after,trials,kinds: %i[outputs stores])
  p gained: (witness[1].keys-old.keys).size, lost: (old.keys-witness[1].keys).size,
    consumers: witness[1].values.count { |proof| proof.assumptions.include?(:product_consumer) }
end
