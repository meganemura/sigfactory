# frozen_string_literal: true

require_relative "chain_results"
require_relative "operand_inputs"

module Chain
  class PacketResults < ChainResults
    class Calls < OperandInputs
      attr_reader :evidence,:edges,:trace

      def prepare_packets(model,extra)
        @model = model
        prepare_actuals(extra)
        @sites = @calls.values + extra.map(&:node)
        @groups,@flows = {},{}
      end

      def packets(key)
        @trace,@depth,@uncertain,@forwarded = [],0,Set.new,{}
        @evidence = Set[:reviewed_entry,:all_calls,:fixed_definitions,:argument_binding]
        @edges = [fee(key)]
        throw :blocked,:body unless defs.fetch(key,[]).one?
        @key = key
        @params = defs.fetch(key).first.parameters
        throw :blocked,:parameters unless @params
        anchor = false
        kept = possible_calls(key,@params).filter_map do |kind,call|
          throw :blocked,:indirect unless kind==:name
          location = route(call,key,@edges)
          @trace << location
          next if location==:elsewhere
          throw :blocked,:callback if call.block
          anchor ||= location==:here
          throw :blocked,:binding unless Hash===nominal_bindings(@params,call)
          call
        end
        throw :blocked,:no_anchor unless anchor
        kept
      end

      def read(call,name)
        id = parameter_id(@key,name)
        key,params,param = @formal_index.fetch(id) { throw :blocked,:formal }
        throw :blocked,:formal unless key==@key && params.equal?(@params)
        operand(id,call,params,param,@edges)
      end
    end

    attr_reader :routes,:outcomes

    def initialize(table,late)
      super
      @calls_index = Calls.new(table,late)
      @routes = {}
      @outcomes = Hash.new { |h,k| h[k]=[] }
    end

    def index(root,pins)
      tree = Prism.parse(Input.read(root)).value
      @calls_index.setup(tree,NominalCalls.locations(root),pins)
      @extra = ProductCallers.read(root).auxiliary_sites
      super
    end

    def self.candidate?(body)
      params = body.parameters&.compact_child_nodes || []
      ResponseRoute.nodes(body).any? do |n|
        Prism::CallNode===n && Prism::LocalVariableReadNode===n.receiver &&
          params.any? { |p| p.respond_to?(:name) && p.name==n.receiver.name }
      end
    end

    def eligible?(id)
      super
      @targets.fetch(id,[]).any? { |_,body,_| self.class.candidate?(body) }
    end

    def required_evidence = :packet_result

    def apply(model)
      @calls_index.prepare_packets(model,@extra)
      @fees = {}
      copy = super
      prices = model.prices.dup
      @fees.each do |id,fees|
        next unless Array===audit[id]
        fees.uniq.each do |token|
          unless prices.key?(token)
            copy.graph.add(token,:review,stop: :outside)
            prices[token] = :review
          end
          copy.graph.add(id,:gate,source:token) unless copy.graph.rows[id].any? { |e| e.source==token && e.kind==:gate }
        end
      end
      copy.instance_variable_set(:@prices,prices)
      copy
    end

    def summarize(body,key,host,eigen,depth)
      return super unless depth.zero?
      result = catch(:blocked) do
        packets = @calls_index.packets(key)
        # Evaluate every packet even after one fails. Partial outcomes
        # are diagnostic only. No branch can be removed from the join.
        attempts = packets.map do |call|
          @packet,@arguments = call,{}
          events[@current] << :packet
          status = catch(:blocked) do
            catch(:stop) do
              terms = super(body,key,host,eigen,depth)
              throw :blocked,:no_result if terms.empty?
              terms
            end
          end
          @outcomes[@current] << (Array===status ? :complete : status)
          status
        end
        failed = attempts.find { |r| Symbol===r }
        throw :blocked,failed if failed
        outputs = attempts.flatten(1)
        @needs.merge(@calls_index.evidence)
        @calls_index.edges.each do |edge|
          @needs.merge(edge.requires)
          case edge.kind
          when :gate then (@fees[@current] ||= []) << edge.source
          when :receiver_evidence then @sources << edge.source
          else throw :blocked,:bad_edge
          end
        end
        outputs
      end
      throw :stop,result unless Array===result
      result
    ensure
      if depth.zero?
        @routes[@current] = @calls_index.trace
        @packet = nil
      end
    end

    def incoming(name,ctx)
      return super unless ctx[3].zero? && @packet
      @arguments[name] ||= begin
        id = parameter_id(ctx.first,name)
        terms = catch(:blocked) do
          @calls_index.read(@packet,name).flat_map do |edge|
            if edge.literal
              [edge.literal]
            elsif edge.source && edge.source!=@current
              product(edge.source)
            else
              throw :blocked,:recursive_source
            end
          end
        end
        if Symbol===terms
          # A product bound applies to every call. Keep it as evidence
          # if this particular operand could not be specialized.
          throw :blocked,terms unless @model.seeds.key?(id)
          events[@current] << :formal_bound
          product(id)
        else
          @needs << :packet_result
          terms
        end
      end
    end

    # Condition only on an unchanged formal with a definite Boolean
    # interpretation for this invocation. Never prune on a paid variable.
    def value(node,ctx)
      if ctx[3].zero? && @packet && (Prism::IfNode===node || Prism::UnlessNode===node) &&
          Prism::LocalVariableReadNode===node.predicate
        body = ctx.last
        flow = @flows[body] ||= ExitSlice.analyze(body)
        origins = flow&.values&.fetch(node.predicate,nil)
        if origins&.one? && ExitSlice::Param===origins.first
          terms = catch(:blocked) { incoming(origins.first.name,ctx) }
          if Array===terms && !terms.empty? && terms.all? { |t| %w[false nil true].include?(t) } && terms.map { |t| t=="true" }.uniq.size==1
            yes = Prism::IfNode===node
            other = yes ? node.subsequent : node.else_clause
            events[@current] << :pruned
            return value((terms.first=="true")==yes ? node.statements : other,ctx)
          end
        end
      end
      super
    end
  end
end
