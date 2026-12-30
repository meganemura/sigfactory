# frozen_string_literal: true

require_relative "chain_results"

module Chain
  class KeywordResults < ChainResults
    def eligible?(id)
      super
      @targets.fetch(id,[]).any? { |_,d,_| ResponseRoute.nodes(d).any? { |n| Prism::KeywordHashNode===n } }
    end

    def required_evidence = :keyword_binding

    module Transfer
      def packet(node)
        args = node.arguments&.arguments
        return unless args && Prism::KeywordHashNode===args.last
        args.last
      end

      def normalize(node)
        args = node.arguments.arguments
        throw :stop,:forward if args.any? { |a| Prism::SplatNode===a || Prism::ForwardingArgumentsNode===a }
        pairs = args.last.elements.flat_map do |pair|
          next [pair] if Prism::AssocNode===pair
          throw :stop,:dynamic_keys unless Prism::AssocSplatNode===pair && Prism::HashNode===pair.value
          pair.value.elements
        end
        throw :stop,:dynamic_keys unless pairs.all? { |p| Prism::AssocNode===p && Prism::SymbolNode===p.key }
        keys = pairs.map { |p| p.key.unescaped.to_sym }
        throw :stop,:duplicate unless keys.uniq.size==keys.size
        actual = args[0...-1]
        actual << args.last.copy(elements:pairs) unless pairs.empty?
        [node.copy(arguments:actual.empty? ? nil : node.arguments.copy(arguments:actual)),keys]
      end

      def invoke(host,eigen,node,depth)
        return super unless packet(node)
        events[@current] << :packet
        throw :stop,:dynamic if Requirements::REFLECTION.include?(node.name) || node.name==:method_missing
        expanded,keys = normalize(node)
        owner,side,info = lookup(host,eigen,node.name.to_s)
        if !node.block && (info==0 || (Array===info && info[2]==node.name.to_s && info.first.to_s.start_with?("/runbox/gems/")))
          argc = node.arguments.arguments.length-1
          receiver = eigen ? nil : "::#{host}"
          # Do not prune overloads by unknown operand types.
          resolution = if info==0
                         @pins.resolve(owner,side,node.name.to_s,argc,keywords:keys,receiver:receiver)
                       else
                         @pins.gem_contract(info.first,owner,side,node.name.to_s,
                           actual:Array.new(argc),keywords:keys,receiver:receiver)
                       end
          if Array===resolution && !resolution.first.empty? && resolution.first.all? { |t| Graph.exact?(t) }
            events[@current] << :contract
            @needs.merge(%i[keyword_binding fixed_definitions rbs])
            @used.merge(resolution.last)
            return resolution.first.to_a
          end
        end
        preserve_demand(expanded,node) { super(host,eigen,expanded,depth) }
      end

      def preserve_demand(expanded,node)
        previous = @demand
        @demand = expanded if previous.equal?(node)
        yield
      ensure
        @demand = previous
      end

      def incoming(name,ctx)
        if @frame && packet(@frame.node)
          params = ctx.last.parameters
          if params&.keywords&.any? { |p| p.name==name }
            events[@current] << :named
            @needs << :keyword_binding
          end
        end
        super
      end

      def send_result(node,ctx)
        return super unless @frame && (hash = packet(@frame.node)) && Prism::LocalVariableReadNode===node.receiver
        return super unless %i[[] fetch].include?(node.name) && !node.block && !node.safe_navigation?
        body = ctx.last
        return super unless Prism::StatementsNode===body.body && body.body.body==[node]
        params = body.parameters
        return super unless params && params.optionals.empty? && params.keywords.all? { |p| Prism::RequiredKeywordParameterNode===p }
        args = node.arguments&.arguments || []
        return super unless args.one? && Prism::SymbolNode===args.first
        mapping = Binding.match(params.copy(block:nil),@frame.node,expand_rest:true,positional_hash:true)
        throw :stop,mapping if Symbol===mapping
        key = args.first.unescaped.to_sym
        name = node.receiver.name
        if Prism::KeywordRestParameterNode===params.keyword_rest && params.keyword_rest.name==name
          events[@current] << :rest
          excluded = params.keywords.map(&:name)
        elsif mapping.dig(name,1).equal?(hash)
          events[@current] << :positional
          excluded = []
        else
          return super
        end
        throw :stop,:hash_override unless lookup("Hash",false,node.name.to_s)==["Hash",false,0]
        @needs.merge(%i[fixed_definitions keyword_binding])
        pair = hash.elements.find { |p| p.key.unescaped.to_sym==key } unless excluded.include?(key)
        if !pair && node.name==:[]
          throw :stop,:hash_default unless lookup("Hash",false,"default")==["Hash",false,0]
          return ["nil"]
        end
        throw :stop,:missing_fetch unless pair
        evaluate_actual(pair.value)
      end

      def evaluate_actual(expr)
        previous = @frame
        @frame = previous.parent
        value(expr,previous.context)
      ensure
        @frame = previous
      end
    end
    include Transfer
  end
end
