# frozen_string_literal: true

require_relative "product_generated"

module Chain
  # A paid coverage review asserts inclusion, never equality: extra
  # calls can widen the input but cannot eliminate a real alternative.
  class ProductUnion < ProductActuals
    STOPS = %i[parameter_shape argument_shape no_visible_call].freeze

    def apply_union(model,original,extra)
      prepare_actuals(extra)
      @sites = @calls.values + extra.map(&:node)
      @groups = {}
      targets = model.targets.reject { |id| model.missing.include?(id) }.select do |id|
        stops = model.graph.rows.fetch(id,[]).filter_map(&:stop)
        !stops.empty? && (stops - STOPS).empty?
      end
      apply_hints(model,original,targets.to_h { |id| [id,true] },[])
    end

    def possible_calls(key,params)
      @groups[key] ||= @sites.filter_map do |call|
        route = IndirectTuples.candidate(key,call)
        route ||= EntryRoutes.route(key,call,params,false)
        [route,call] if route
      end
    end

    # A same-name call to an unrelated owner must never be the only
    # witness. Require a concrete destination before widening the inputs.
    def anchor(calls,key)
      calls.each do |kind,call|
        next unless %i[name constructor].include?(kind)
        owner = @contexts[call]
        next unless owner && !@in_block.include?(call)
        next if call.receiver && !%i[self_node constant_read_node constant_path_node local_variable_read_node].include?(call.receiver.type)
        status = catch(:blocked) do
          enter(owner)
          target_of(call,owner,key)
        end
        next unless status == :here
        req = @needs.to_a | %i[lexical_self body_identity]
        req |= %i[ordinary_new constant_identity] if kind == :constructor
        return [req,@dependencies.map { |dep| Edge.new(:receiver_evidence,dep,nil,nil,req,nil) }]
      end
      throw :blocked,:no_anchor
    end

    def has_call?(calls) = calls.any? { |kind,_| %i[name constructor job].include?(kind) }

    def replacement(id,edges,_index)
      key,params,param = @formal_index.fetch(id) { throw :blocked,:definition }
      calls = possible_calls(key,params)
      throw :blocked,:absent unless has_call?(calls)
      throw :blocked,:aggregate if [params.rest,params.keyword_rest,params.block].include?(param)
      needs = %i[all_calls reviewed_entry argument_binding fixed_definitions input_superset]
      out = (@original.rows.fetch(id,[]) + edges).select { |e| e.kind == :gate }.uniq
      throw :blocked,:fee unless out.all? { |e| @reviews.include?(e.source) }
      calls.each_with_index do |(kind,call),i|
        throw :blocked,:indirect unless %i[name constructor].include?(kind)
        throw :blocked,:forwarding if call.block && !call.block.is_a?(Prism::BlockNode)
        plain = call.copy(block: nil)
        mapping = nominal_bindings(params,plain)
        throw :blocked,:binding unless Hash === mapping
        mode,expr = mapping[param.name]
        throw :blocked,:shape unless expr && %i[actual default].include?(mode)
        req = kind == :constructor ? needs | %i[ordinary_new constant_identity] : needs
        literal = ProductCallers::TYPES[expr.type]
        if literal
          out << Edge.new(:actual,nil,literal,nil,req,nil)
          next
        end
        throw :blocked,:default if mode == :default
        scope = @contexts[call] || throw(:blocked,:scope)
        leaves = enter(scope).values[expr]
        throw :blocked,:unknown unless leaves && !leaves.empty?
        if @in_block.include?(call)
          throw :blocked,:capture unless leaves.all? { |v| ExitSlice::Param === v }
        end
        out.concat(records(Edge.new(:actual,nil,nil,nil,req,nil),leaves))
        leaves.grep(Prism::CallNode).each_with_index do |_,j|
          fee = "dispatch:" + JSON.generate([id,"producer",i,j])
          out << Edge.new(:gate,fee,nil,nil,[],nil)
        end
      end
      conditions,evidence = anchor(calls,key)
      out.map! { |edge| edge.kind == :actual ? edge.with(requires: edge.requires | conditions) : edge }
      out.concat(evidence)
      token = "dispatch:" + JSON.generate([method_id(key),"coverage"])
      out << Edge.new(:gate,token,nil,nil,[],nil)
      out.uniq
    end
  end
end
if $PROGRAM_NAME == __FILE__
  abort "supply ROOT LOOKUP SNAPSHOT GEMS PRODUCT PREVIOUS for each app" unless ARGV.size == 24
  inputs = ARGV.each_slice(6).to_a
  before,after = [],[]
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
    after << union.apply_union(before.last,original,Chain::ProductCallers.read(root).auxiliary_sites)
    p batches: union.batches, failures: union.failures.values.tally
  end
  old = Chain::ProductBaseline.measure(before)[1]
  witness = Chain::ProductBaseline.measure(after)
  p Chain::ProductBaseline.summary(after,witness: witness)
  p gained: (witness[1].keys-old.keys).size, lost: (old.keys-witness[1].keys).size,
    union: witness[1].values.count { |proof| proof.assumptions.include?(:input_superset) }
end
