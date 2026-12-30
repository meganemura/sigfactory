# frozen_string_literal: true

require_relative "product_chains"
require_relative "exit_slice"
require_relative "product_holdout"

module Chain
  class ProductSlices < ProductChains
    attr_reader :stops, :changes

    def enter(key)
      bodies = defs.fetch(key,[])
      throw :blocked,:multiple unless bodies.one?
      @key = key
      @locals = {}
      @written = @rebound = ResponseRoute.nodes(bodies.first).filter_map do |n|
        n.name if n.type.to_s.match?(/local_variable_.*(write|target)/)
      end.to_set
      @slices[key] ||= ExitSlice.analyze(bodies.first) || throw(:blocked,:scope)
    end

    # A normal super return uses the next definition, not the current
    # method. Verify both positions and every recorded subclass suffix.
    def super_result(node)
      return if node.block
      name = @key.first.delete_prefix("::")
      eigen,message = @key.drop(1)
      return unless @modules.dig(name,"class") && !eigen
      chain = @modules.dig(name,"objects")
      return unless chain&.first == name
      here = lookup_chain(chain,message)
      below = lookup_chain(chain.drop(1),message)
      return unless here && below
      return unless @descendants.fetch(name,[]).all? do |sub|
        path = @modules.dig(sub,"objects")
        i = path.index(name)
        i && lookup_chain(path.drop(i+1),message) == below
      end
      destinations = [here,below].map do |owner,single,info|
        return unless Array === info && info[2] == message
        k = ["::#{owner}",single,message]
        bodies = defs.fetch(k,[])
        return unless bodies.one?
        line = bodies.first.location.start_line
        _,file,start = @locations.find { |limit,*| limit >= line }
        return unless file && info[0] == "/runbox/app#{file}" && info[1] == line-start
        k
      end
      return unless destinations.first == @key && destinations.last != @key
      method_id(destinations.last)
    end

    def records(edge,leaves)
      throw :blocked,:unreachable if !leaves || leaves.empty?
      leaves.flat_map do |leaf|
        @dependencies = Set.new
        @needs = Set[:binding_identity,:no_hidden_write,:ordinary_control,:exit_coverage]
        @signatures = []
        source = nil
        types = case leaf
                when :nil then ["nil"]
                when ExitSlice::Param
                  source = parameter_id(@key,leaf.name)
                  []
                when Prism::InstanceVariableReadNode, Prism::InstanceVariableOrWriteNode
                  throw :blocked,:field if @key[1] || @dynamic.include?(@key.first)
                  @needs.merge(%i[field_identity all_stores after_initialization])
                  source = field(@key,leaf.name)
                  []
                when Prism::SuperNode, Prism::ForwardingSuperNode
                  source = super_result(leaf) || throw(:blocked,:super)
                  @needs.merge(%i[fixed_definitions receiver_ancestry body_identity])
                  []
                when Prism::CallNode
                  result = catch(:unknown) { evaluate(leaf) }
                  if result && !result.empty? && result.all? { |v| Graph.exact?(v) }
                    result
                  else
                    source = catch(:unknown) do
                      recv = leaf.receiver
                      type = if !recv || Prism::SelfNode === recv
                               throw :unknown unless @modules.dig(@key.first.delete_prefix("::"),"class")
                               @key[1] ? "singleton(#{@key.first})" : @key.first
                             else
                               seed(recv,@key,receiver: true)
                             end
                      terminal(type,leaf) if type
                    end
                    throw :blocked,:call unless source
                    @needs << :fixed_definitions
                    []
                  end
                when :unknown then throw :blocked,:unknown
                else
                  [ProductCallers::TYPES.fetch(leaf.type) { throw :blocked,leaf.type }]
                end
        needs = edge.requires | @needs.to_a
        out = @dependencies.map { |d| Edge.new(:receiver_evidence,d,nil,nil,[],nil) }
        if source
          throw :blocked,:outside unless @available.include?(source) || @external.include?(source)
          out << Edge.new(edge.kind,source,nil,nil,needs,nil)
        end
        types.each { |t| out << Edge.new(edge.kind,nil,t,nil,needs,nil) }
        out
      end
    end

    def store_records(id,edges)
      sites = @stores_by_slot.fetch(id,[])
      throw :blocked,:hidden_store unless sites.size == edges.size && !sites.empty?
      out = sites.flat_map do |key,write|
        throw :blocked,:other_store unless Prism::InstanceVariableOrWriteNode === write || Prism::InstanceVariableTargetNode === write
        throw :blocked,:field if key[1] || @dynamic.include?(key.first) ||
          @writers.include?(write.name.to_s.delete_prefix("@"))
        flow = enter(key)
        edge = Edge.new(:write,nil,nil,nil,%i[all_stores field_identity after_initialization],nil)
        records(edge,flow.values[Prism::InstanceVariableTargetNode === write ? write : write.value])
      end
      out << Edge.new(:write,nil,"nil",nil,%i[all_stores field_identity before_first_write],nil)
      out
    end

    def replacement(id,edges,index)
      original = edges.select(&:stop)
      throw :blocked,:alignment unless index && original == index.map(&:first)
      kept = edges.reject(&:stop)
      complex = original.select { |e| e.stop == :complex_store }
      kept += store_records(id,complex) unless complex.empty?
      index.each do |edge,site|
        next if edge.stop == :complex_store
        if edge.stop == :control_flow
          key = @method_keys[id] || throw(:blocked,:alignment)
          leaves = enter(key).returns
          edge = edge.with(requires: edge.requires | [:body_identity])
        else
          throw :blocked,:alignment unless site
          key,type,start,finish = site
          node = @roots[[[start,finish],type]] || throw(:blocked,:alignment)
          leaves = enter(key).values[node]
        end
        kept += records(edge,leaves)
      end
      kept.uniq
    end

    # Rebuild the receiver pass after hiding the product result. Otherwise
    # a prior substitution can indirectly expose the held-out answer.
    def check_slices(row,inventory,paths,sites)
      targets = row.first.rows.filter_map do |id,edges|
        next unless ProductBaseline.category(inventory[id]) == :product
        blocked = edges.filter_map(&:stop)
        id if blocked.any? && (blocked - ProductOpportunities::GROUPS[:expression_flow]).empty?
      end.to_set
      masked = inventory.merge(targets.to_h { |k| [k,[:untyped,nil]] })
      earlier = apply_paths(row,masked,paths)
      trial = apply_slices(earlier,sites)
      proofs = trial.replay(trial.prices.select { |_,p| p == :review }.keys)
      linked = changes.flatten.to_set & targets
      states = linked.filter_map do |id|
        next unless proofs[id]
        raise "holdout leak" if proofs[id].products.intersect?(targets)
        actual = ProductHoldout.normalize(proofs[id].types)
        expected = ProductHoldout.normalize([inventory.fetch(id)[1]])
        if actual == expected then :equal
        elsif expected.subset?(actual) && actual - expected == Set["nil"] then :extra_nil
        elsif expected.subset?(actual) then :wider
        elsif actual.subset?(expected) then :narrower
        else :different
        end
      rescue RBS::ParsingError
        :unparsed
      end
      {masked: targets.size, linked: linked.size, comparisons: states.tally}
    end

    def apply_slices(model,sites)
      @available = model.slots
      @external = model.prices.select { |_,v| v == :external }.keys.to_set
      @reviews = model.prices.select { |_,v| v == :review }.keys.to_set
      @stores_by_slot = Hash.new { |h,k| h[k] = [] }
      @method_keys = {}
      defs.each do |key,ds|
        @method_keys[method_id(key)] = key
        next if key[1]
        ds.each do |d|
          ResponseRoute.nodes(d).each do |n|
            next unless n.type.to_s.start_with?("instance_variable_") &&
              !n.is_a?(Prism::InstanceVariableReadNode) && !n.is_a?(Prism::InstanceVariableWriteNode)
            @stores_by_slot[field(key,n.name)] << [key,n]
          end
        end
      end
      @slices,@stops,@changes = {},{},[]
      copy = model.dup
      graph = Graph.new
      graph.rows.merge!(model.graph.rows)
      copy.instance_variable_set(:@graph,graph)
      copy.instance_variable_set(:@requirements,nil)
      pending = model.targets.select do |id|
        stops = graph.rows.fetch(id,[]).filter_map(&:stop)
        !stops.empty? && (stops - ProductOpportunities::GROUPS[:expression_flow]).empty?
      end.to_set
      loop do
        @known = copy.replay(@reviews,all: true)
        batch = {}
        pending.each do |id|
          result = catch(:blocked) { replacement(id,graph.rows.fetch(id),sites[id]) }
          if Array === result
            batch[id] = result
            @stops.delete(id)
          else
            @stops[id] = result
          end
        end
        break if batch.empty?
        @changes << batch.keys
        pending.subtract(batch.keys)
        graph.rows.merge!(batch)
      end
      copy
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "supply ROOT LOOKUP SNAPSHOT GEMS PRODUCT PREVIOUS for each app" unless ARGV.size == 24
  inputs = ARGV.each_slice(6).to_a
  rows = Chain::ProductRun.graphs(inputs)
  paths = []
  models = inputs.each_with_index.map do |(root,project,dir,gems,product,_),i|
    inv = inventory(product)
    audit = Chain::LateNames.new
    audit.inventory(dir,gems)
    table = JSON.parse(File.read(File.join(dir,"out/table.json")))
    lines = Chain::NominalCalls.locations(root)
    rbs = Chain::FixedContracts.load(root,gems)
    callers = Chain::ProductCallers.read(root).verify(table,audit.named,lines,rbs: rbs)
    row = callers.apply(rows.fetch(i),inv)
    sites = Chain::ProductSites.collect_positions(root,project)
    paths << sites
    scan = Chain::ProductSlices.new(table,audit.named).setup(Prism.parse(Input.read(root)).value,lines,rbs)
    earlier = scan.apply_paths(row,inv,sites)
    expressions = Chain::ExpressionSites.collect_sites(root,project)
    later = scan.apply_slices(earlier,expressions)
    p barriers: scan.stops.values.tally, batches: scan.changes.map(&:size)
    p scan.check_slices(row,inv,sites,expressions)
    later
  end
  raise "population drift" unless models.sum { |m| m.slots.size } == 3934
  p Chain::ProductBaseline.summary(models)
  p Chain::ProductOpportunities.next_bounds(models,paths)
end
