# frozen_string_literal: true

require_relative "opaque_results"
require_relative "store_bounds"
require_relative "product_binding"

module Chain
  # One return bound for the entire pinned definition in one app.
  # It remains a priced variable, even for a single invocation. Never
  # generalize the observed type of one call or dispatch on the variable.
  class SharedResults < OpaqueResults
    STOPS = %i[call_result external_call external_constructor].freeze
    class Stores < StoreBounds
      attr_accessor :evaluator
      def bound(node,key,_model)
        throw :stop,:complex_store unless Prism::InstanceVariableWriteNode===node ||
          Prism::InstanceVariableOrWriteNode===node
        evaluator.contextual(node.value,key,defs.fetch(key).first)
      end
    end

    class Arguments < ProductBinding
      def inputs(id,model,evaluator)
        @seeds = model.seeds
        key,params,param = (@formals ||= defs.each_with_object({}) do |(k,ds),h|
          next unless ds.one? && ds.first.parameters
          ps = ds.first.parameters
          formals(ps).each { |p| h[parameter_id(k,p.name)] = [k,ps,p] }
        end).fetch(id) { throw :stop,:formal }
        throw :stop,:aggregate if [params.rest,params.keyword_rest,params.block].include?(param)
        products = Set.new
        results = @sites.flat_map do |site|
          call = site.node
          unless IndirectTuples.candidate(key,call)
            throw :stop,:indirect if EntryRoutes.route(key,call,params,site.view)
            next []
          end
          match = destination(site,key,products)
          next [] if match==:elsewhere
          throw :stop,:unverified unless match==:here
          mapping = @lookup.nominal_bindings(params,call)
          throw :stop,:binding unless Hash===mapping
          mode,arg = mapping[param.name]
          scope = mode==:default ? key : site.owner
          throw :stop,:binding unless scope && %i[actual default].include?(mode) && defs.fetch(scope,[]).one?
          evaluator.contextual(arg,scope,defs.fetch(scope).first)
        end
        throw :stop,:absent if results.empty?
        [results.uniq,products]
      end
    end

    def initialize(table,late)
      super
      @table = table
      @pinned = {}
    end

    def index(root,pins)
      super
      @stores = Stores.new(@table,@late).index(root)
      @stores.evaluator = self
      @arguments = Arguments.read(root).verify(@table,@late,NominalCalls.locations(root),rbs:pins)
      self
    end

    def contextual(expr,key,body)
      owner = key.first.delete_prefix("::")
      hosts = @hosts.fetch(owner,[]).dup
      hosts << owner if key[1]
      throw :stop,:no_host if hosts.empty?
      hosts.uniq.flat_map { |h| value(expr,[key,h,key[1],0,body]) }.uniq
    end

    def eligible?(id)
      @current = id
      STOPS.include?(@model.graph.rows.fetch(id,[]).map(&:stop).compact.first)
    end

    def receiver_terms(node,ctx)
      previous = @as_receiver
      @as_receiver = true
      super
    ensure
      @as_receiver = previous
    end

    def opaque_source?(id)
      !@as_receiver && super
    end

    def external_id?(id)
      @model.prices[id]==:external || @proposed.include?(id)
    end

    # Do not introduce an external variable to stand in for just one
    # target. Remove each such proposal, then reconsider its partners.
    def retain_shared(copy,prices)
      candidates = audit.select { |_,terms| Array===terms }
      loop do
        counts = Hash.new(0)
        candidates.each_value do |terms|
          terms.grep(Slot).map(&:id).uniq.each { |id| counts[id]+=1 if @proposed.include?(id) }
        end
        dropped = candidates.select do |_,terms|
          terms.grep(Slot).any? { |v| @proposed.include?(v.id) && counts[v.id]<2 }
        end
        if dropped.empty?
          counts.each_key do |id|
            raise "price collision" if prices.key?(id) || copy.graph.rows.key?(id)
            prices[id] = :external
            copy.graph.add(id,:external,stop: :outside)
          end
          break
        end
        dropped.each_key do |id|
          audit[id] = :single_use
          candidates.delete(id)
          contracts.delete(id)
          copy.graph.rows[id] = @model.graph.rows.fetch(id)
          gate = "review:shared:#{id}"
          copy.graph.rows.delete(gate)
          prices.delete(gate)
        end
      end
    end

    def token(owner,side,info,msg)
      return unless Array===info && info[2]==msg && info.first.to_s.start_with?("/runbox/gems/")
      id = "external:" + JSON.generate([["::#{owner}",side,msg],nil])
      return if @model.prices.key?(id) && @model.prices[id]!=:external
      @pinned.fetch(id) do
        pin = @pins.pinned_source(info.first)
        return unless Array===pin
        hits = bodies(pin.last).count do |key,d|
          key==["::#{owner}",side,msg] && d.location.start_line==info[1]
        end
        @proposed << id if hits==1 && !@model.prices.key?(id)
        @pinned[id] = hits==1 ? id : nil
      end
    end

    def invoke(host,eigen,node,depth)
      msg = node.name.to_s
      owner,side,info = lookup(host,eigen,msg)
      unless @as_receiver || node.block || node.safe_navigation? || node.attribute_write? ||
          Requirements::REFLECTION.include?(node.name) || %i[send public_send __send__ method_missing initialize].include?(node.name)
        id = token(owner,side,info,msg)
        if id
          @needs.merge(%i[fixed_definitions external_coverage pinned_gem_body])
          return [Slot.new(id)]
        end
      end
      super
    end

    def shared?(rows)
      rows.any? { |term| Slot===term && external_id?(term.id) }
    end

    def proof(id)
      terms = super
      throw :stop,:no_external unless shared?(terms)
      @needs << :shared_result
      terms
    end

    def apply(model)
      @proposed = Set.new
      @pinned.clear
      copy = super
      graph = copy.graph
      prices = model.prices.dup
      model.targets.grep(/^[vp]:/).each do |id|
        next if model.missing.include?(id) || !model.requirements.fetch(id).empty? || !eligible?(id)
        @steps,@sources,@needs,@used = 0,Set.new,Set[:body_identity,:fixed_definitions,:host_coverage,:shared_result],Set.new
        status = catch(:stop) do
          if id.start_with?("v:")
            @needs.merge(%i[all_stores field_identity reviewed_storage])
            terms = @stores.bounds(id,model).flatten(1)+["nil"]
          else
            @needs.merge(%i[entry_coverage binding_identity])
            terms,products = @arguments.inputs(id,model,self)
            @sources.merge(products)
          end
          throw :stop,:no_external unless shared?(terms)
          terms.uniq
        end
        audit[id] = status
        next unless Array===status
        graph.rows[id] = graph.rows.fetch(id,[]).select { |e| e.kind==:gate }
        gate = "review:shared:#{id}"
        prices[gate] = :review
        graph.add(gate,:review,stop: :outside)
        graph.add(id,:gate,source:gate)
        status.each { |term| link(graph,id,term) }
        @sources.each { |src| graph.add(id,:receiver_evidence,source:src) }
        contracts[id] = @used.to_a
      end
      retain_shared(copy,prices)
      copy.instance_variable_set(:@prices,prices)
      copy
    end
  end
end
