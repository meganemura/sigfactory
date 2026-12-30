# frozen_string_literal: true

require_relative "product_external"

module Chain
  class ProductBinding < ProductCallers
    def entry_stop?(edge) = ProductOpportunities::GROUPS[:binding].include?(edge.stop)

    def formals(params)
      params.compact_child_nodes.select { |p| p.respond_to?(:name) && p.name }
    end

    # Calls sharing the name need not share the body. Skip a call only
    # when a fixed receiver identifies a different indexed definition.
    def destination(site,key,products)
      return :unverified if site.view
      call = site.node
      owner = site.owner
      if !owner
        return :unverified unless Prism::ConstantPathNode === call.receiver && call.receiver.slice.start_with?("::")
        owner = ["::Object",false,""]
      end
      if call.name == :new && key.last == "initialize"
        return @lookup.constructor?(call,key,owner) ? :here : :unverified
      end
      receiver = call.receiver
      if Prism::ConstantReadNode === receiver || Prism::ConstantPathNode === receiver
        dest, = @lookup.resolve(call,owner,@lines)
        return :elsewhere if dest && dest != key
      end
      matched?(site,key,products) ? :here : :unverified
    end

    def evidence(key,params,param,ids,products)
      return :aggregate if [params.rest,params.keyword_rest,params.block].include?(param)
      values = []
      @sites.each do |site|
        call = site.node
        kind = IndirectTuples.candidate(key,call)
        unless kind
          return :indirect if EntryRoutes.route(key,call,params,site.view)
          next
        end
        return :indirect unless %i[name constructor].include?(kind)
        match = destination(site,key,products)
        next if match == :elsewhere
        return match unless match == :here
        map = Binding.match(params.copy(block: nil),@lookup.expanded_call(call),expand_rest: true,positional_hash: true)
        return map unless Hash === map
        mode,node = map[param.name]
        return :shape unless node && %i[actual default].include?(mode)
        scope = mode == :default ? key : site.owner
        value = input(node,scope,ids)
        return :unknown unless value
        values << [value,Prism::CallNode === node]
      end
      values.empty? ? :absent : values
    end

    def bind(model)
      ids = model.slots.to_a
      fees = model.prices.select { |_,v| v == :review }.keys.to_set
      extra = model.prices.select { |_,v| v == :external }.keys.to_set
      inv = model.seeds.transform_values { |t| [:typed,t] }
      model.targets.each do |id|
        next if model.missing.include?(id)
        edges = model.graph.rows.fetch(id,[])
        next if edges.any? { |e| e.stop && !entry_stop?(e) }
        inv[id] = [:untyped,nil]
      end
      graph,_,_,checks = apply([model.graph,ids,extra,fees,model.missing],inv)
      copy = model.dup
      copy.instance_variable_set(:@graph,graph)
      copy.instance_variable_set(:@prices,model.prices.merge(checks.to_h { |id| [id,:review] }))
      copy.instance_variable_set(:@requirements,nil)
      copy
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "supply ROOT LOOKUP SNAPSHOT GEMS PRODUCT PREVIOUS for each app" unless ARGV.size == 24
  inputs = ARGV.each_slice(6).to_a
  before,after = [],[]
  Chain::ProductExternal.four(inputs) do |i,scan,_,model,paths,original,index,*facts|
    before << scan.apply_external(model,original,paths,index)
    table,late,lines,pins = facts
    binder = Chain::ProductBinding.read(inputs[i].first).verify(table,late,lines,rbs: pins)
    after << binder.bind(before.last)
    p outcomes: binder.outcomes.values.tally
  end
  old = Chain::ProductBaseline.measure(before)[1]
  witness = Chain::ProductBaseline.measure(after)
  p Chain::ProductBaseline.summary(after,witness: witness)
  p gained: (witness[1].keys-old.keys).size, lost: (old.keys-witness[1].keys).size
end
