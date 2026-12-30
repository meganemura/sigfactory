# frozen_string_literal: true

require_relative "keyword_results"
require_relative "coordinate_results"

module Chain
  # Resolve the actual singleton chain. The definition may be inherited
  # or supplied by an extended module. Its owner need not be the result.
  class FactoryResults < KeywordResults
    def self.candidate?(n)
      Prism::CallNode===n && n.arguments &&
        (Prism::ConstantReadNode===n.receiver || Prism::ConstantPathNode===n.receiver)
    end

    def eligible?(id)
      super
      @targets.fetch(id,[]).any? { |_,d,_| ResponseRoute.nodes(d).any? { |n| self.class.candidate?(n) } }
    end

    def required_evidence = :factory_binding

    module Transfer
      def initialize(table,late)
        super
        @coordinates = CoordinateResults.new(table,late)
      end

      # Include module_function copies and concern methods. Their active
      # file, original name and line must still match at invocation.
      def declarations(node,owner="",singleton=false,out=[])
        @coordinates.declarations(node,owner,singleton,out)
      end

      def signature(owner,side,info,call,keys,intermediate)
        args = call.arguments&.arguments || []
        args = args.take(args.size-1) if packet(call)
        # A nominal upper bound does not establish a literal overload.
        actual = args.map { |arg| NominalSeeds::LITERALS[arg.type] }
        mode = intermediate ? :dispatch : false
        name = call.name.to_s
        result = if info==0
                   @pins.resolve(owner,side,name,actual.size,actual,keywords:keys,intermediate:mode)
                 elsif Array===info && info.first.to_s.start_with?("/runbox/gems/")
                   @pins.gem_contract(info.first,owner,side,name,actual:actual,keywords:keys,intermediate:mode)
                 end
        return unless Array===result
        types,used = result
        throw :stop,:contract if types.empty? || !types.all? { |t| Graph.exact?(t) || (intermediate && %w[::Array ::Hash ::Set ::Proc].include?(t)) }
        @needs << :rbs
        @used.merge(used)
        events[@current] << :signature
        types.to_a
      end

      def verify_binding(body,call)
        params = body.parameters
        unless params
          throw :stop,:arity if call.arguments
          return
        end
        bindings = Binding.match(params.copy(block:nil),call,expand_rest:true,positional_hash:true)
        throw :stop,bindings unless Hash===bindings
        events[@current] << :bound
      end

      def invoke(host,eigen,node,depth)
        return super unless eigen && FactoryResults.candidate?(node)
        events[@current] << :factory
        throw :stop,:dynamic if node.block || node.attribute_write? || node.name==:method_missing ||
          Requirements::REFLECTION.include?(node.name)
        throw :stop,:forward if node.arguments.arguments.any? { |a| Prism::SplatNode===a || Prism::ForwardingArgumentsNode===a }
        call,keys = packet(node) ? normalize(node) : [node,[]]
        entry = lookup(host,true,node.name.to_s)
        throw :stop,:factory_lookup unless entry
        owner,side,info = entry
        @needs.merge(%i[factory_binding fixed_definitions])
        if entry==["Class",false,0] && node.name==:new && @modules.dig(host,"class")
          events[@current] << :allocation
          @needs << :ordinary_new
          return ["::#{host}"]
        end
        throw :stop,:alias if Array===info && info[2]!=node.name.to_s
        intermediate = node.equal?(@demand)
        if info==0 || (Array===info && info.first.to_s.start_with?("/runbox/gems/"))
          result = signature(owner,side,info,call,keys,intermediate)
          return result if result
          throw :stop,:unsigned if info==0
          pin = @pins.pinned_source(info.first)
          throw :stop,:pin unless Array===pin
          key = ["::#{owner}",side,node.name.to_s]
          matches = bodies(pin.last).select { |k,d| k==key && d.location.start_line==info[1] }
          throw :stop,:definition unless matches.one?
          verify_binding(matches.first.last,call)
        elsif Array===info && info.first.to_s.start_with?("/runbox/app/app/")
          id = method_id(["::#{owner}",side,node.name.to_s])
          found = @targets.fetch(id,[])
          throw :stop,:definition unless found.one? && found.first.last==info.first && found.first[1].location.start_line==info[1]
          verify_binding(found.first[1],call)
          if !intermediate && id!=@current && @model.targets.include?(id) && !@model.missing.include?(id)
            # Prefer a more precise invocation-specific proof. If it fails,
            # a paid or independently derived whole-method result is valid
            # for this binding. Do not keep evidence from a failed attempt.
            snapshot = [@needs.dup,@sources.dup,@used.dup]
            attempt = catch(:stop) { super(host,eigen,call,depth) }
            return attempt if Array===attempt && !attempt.empty? && attempt.all? { |t| complete?(t) }
            @needs,@sources,@used = snapshot
            events[@current] << :whole_result
            return [OpaqueResults::Slot.new(id)]
          end
        else
          throw :stop,:generated
        end
        preserve_demand(call,node) { super(host,eigen,call,depth) }
      end
    end
    include Transfer
  end
end
