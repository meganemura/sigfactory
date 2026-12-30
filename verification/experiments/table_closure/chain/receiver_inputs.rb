# frozen_string_literal: true

require_relative "routed_inputs"

module Chain
  class ReceiverInputs < RoutedInputs
    attr_reader :traces
    attr_accessor :cohort

    def collect(id)
      @traces ||= {}
      @trace = @traces[id] = []
      throw :blocked,:outside if cohort && !cohort.include?(id)
      @depth = 0
      @evidence = Set[:receiver_origin]
      rows = super
      rows.map { |e| e.kind==:actual ? e.with(requires:e.requires | @evidence.to_a) : e }
    end

    def receiver_set(call,scope,edges)
      original = catch(:blocked) { super }
      return original if Array===original
      throw :blocked,original unless original==:receiver
      @trace << :attempt
      throw :blocked,:context if @in_block.include?(call) && Prism::InstanceVariableReadNode===call.receiver
      hosts = origin_hosts(call.receiver,scope,edges).uniq
      throw :blocked,:receiver if hosts.empty?
      @trace << :finite
      [hosts,false]
    end

    def known_hosts(type)
      names = case type
              when "bool" then %w[TrueClass FalseClass]
              when "nil" then ["NilClass"]
              when "true" then ["TrueClass"]
              when "false" then ["FalseClass"]
              else
                throw :blocked,:unknown_arm unless Graph.exact?(type) || %w[::Array ::Set ::Hash ::Proc].include?(type)
                [type.delete_prefix("::")]
              end
      names.flat_map do |name|
        hosts = @descendants[name]
        throw :blocked,:unknown_host if hosts.empty?
        hosts
      end
    end

    def from_product(id,edges)
      type = @model.seeds[id]
      throw :blocked,:unknown_source unless type
      edges << Edge.new(:receiver_evidence,id,nil,nil,[:product],nil)
      @trace << :product
      ast = RBS::Parser.parse_type(type,require_eof:true)
      @rbs.dispatch_members(ast).flat_map { |arm| known_hosts(arm) }
    rescue RBS::ParsingError
      throw :blocked,:unknown_arm
    end

    def origin_hosts(node,scope,edges)
      @depth += 1
      throw :blocked,:cycle if @depth>12
      case node
      when Prism::LocalVariableReadNode
        leaves(scope,node).flat_map { |leaf| origin_hosts(leaf,scope,edges) }
      when ExitSlice::Param
        from_product(parameter_id(scope,node.name),edges)
      when Prism::InstanceVariableReadNode
        throw :blocked,:field_context if scope[1] || !@modules.dig(scope.first.delete_prefix("::"),"class")
        throw :blocked,:field_context if ResponseRoute.nodes(defs.fetch(scope).first).grep(Prism::BlockNode).any? { |block| ResponseRoute.nodes(block).include?(node) }
        @evidence.merge(%i[field_identity all_stores])
        from_product(field(scope,node.name),edges) | known_hosts("nil")
      when Prism::CallNode
        from_call(node,scope,edges)
      when Prism::ArrayNode then known_hosts("::Array")
      when Prism::HashNode then known_hosts("::Hash")
      when :nil then known_hosts("nil")
      else
        type = ProductCallers::TYPES[node.type] if node.respond_to?(:type)
        throw :blocked,:unknown_arm unless type
        known_hosts(type)
      end
    ensure
      @depth -= 1
    end

    def from_call(node,scope,edges)
      throw :blocked,:dynamic if node.block || node.attribute_write? || node.safe_navigation? ||
        Requirements::REFLECTION.include?(node.name) || node.name==:method_missing
      if node.name==:new && (Prism::ConstantReadNode===node.receiver || Prism::ConstantPathNode===node.receiver)
        type = seed(node,scope)
        throw :blocked,:constructor unless Graph.exact?(type) && @modules.dig(type.delete_prefix("::"),"class")
        @trace << :constructor
        @evidence.merge(%i[ordinary_new constant_identity])
        return [type.delete_prefix("::")]
      end
      hosts,side = receiver_set(node,scope,edges)
      throw :blocked,:no_host if hosts.empty?
      entries = hosts.map { |h| lookup(h,side,node.name.to_s) }
      if @rbs && !node.arguments && entries.all? { |e| e && e.last==0 }
        @evidence << :rbs
        @trace << :native
        return entries.zip(hosts).flat_map do |(owner,eigen,_),host|
          result = @rbs.resolve(owner,eigen,node.name.to_s,0,receiver:side ? nil : "::#{host}",intermediate: :dispatch)
          throw :blocked,:contract unless result && !result.first.empty?
          result.first.flat_map { |t| known_hosts(t) }
        end
      end
      producer(node,scope,edges).flat_map { |e| from_product(e.source,edges) }
    end
  end
end
