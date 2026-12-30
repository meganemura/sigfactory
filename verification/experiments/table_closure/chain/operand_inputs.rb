# frozen_string_literal: true

require_relative "context_inputs"

module Chain
  # Bind first, then interpret the selected value at its own origin.
  # Joins are inclusive. A single unsupported arm rejects the parameter.
  class OperandInputs < ContextInputs
    def scalar(type)
      throw :blocked,:non_scalar unless Graph.exact?(type)
      Edge.new(:actual,nil,type,nil,[],nil)
    end

    def transfer(id,source)
      throw :blocked,:cycle if source==id
      throw :blocked,:unknown_source unless @model.seeds.key?(source) ||
        (@model.targets.include?(source) && !@model.missing.include?(source))
      Edge.new(:actual,source,nil,nil,[],nil)
    end

    def call_value(node,scope,edges)
      throw :blocked,:scope unless scope
      throw :blocked,:dynamic if node.block || node.attribute_write? || node.safe_navigation? ||
        Requirements::REFLECTION.include?(node.name) || node.name==:method_missing
      if node.name==:new && (type = seed(node,scope))
        @trace << :allocation
        @evidence.merge(%i[ordinary_new constant_identity])
        charge(node,scope,edges)
        return [scalar(type)]
      end
      hosts,side = receiver_set(node,scope,edges)
      throw :blocked,:no_host if hosts.empty?
      entries = hosts.map { |h| lookup(h,side,node.name.to_s) }
      if @rbs && !node.arguments && entries.all? { |e| e && e.last==0 }
        types = entries.zip(hosts).flat_map do |(owner,eigen,_),host|
          result = @rbs.resolve(owner,eigen,node.name.to_s,0,receiver:side ? nil : "::#{host}")
          throw :blocked,:contract unless result && !result.first.empty?
          result.first.to_a
        end
        @evidence << :rbs
        @trace << :contract
        charge(node,scope,edges)
        return types.uniq.map { |t| scalar(t) }
      end
      producer(node,scope,edges)
    end

    def charge(node,scope,edges)
      token = [method_id(scope),"input_source",node.location.start_offset]
      edges << Edge.new(:gate,"dispatch:"+JSON.generate(token),nil,nil,[],nil)
    end

    def values_for(id,node,scope,edges,default=false)
      return [scalar("nil")] if node.nil? || node==:nil
      throw :blocked,:unknown_leaf unless Prism::Node===node
      type = ProductCallers::TYPES[node.type]
      return [scalar(type)] if type
      case node
      when Prism::ImplicitNode then values_for(id,node.value,scope,edges,default)
      when Prism::StatementsNode then values_for(id,node.body.last,scope,edges,default)
      when Prism::ParenthesesNode then values_for(id,node.body,scope,edges,default)
      when Prism::ElseNode then values_for(id,node.statements,scope,edges,default)
      when Prism::IfNode,Prism::UnlessNode,Prism::CaseNode,Prism::AndNode,Prism::OrNode
        arms = case node
               when Prism::IfNode then [node.statements,node.subsequent]
               when Prism::UnlessNode then [node.statements,node.else_clause]
               when Prism::CaseNode then node.conditions.map(&:statements)+[node.else_clause]
               else [node.left,node.right]
               end
        @trace << :join
        arms.flat_map { |arm| values_for(id,arm,scope,edges,default) }
      when Prism::LocalVariableReadNode
        throw :blocked,:scope unless scope
        throw :blocked,:default_local if default
        leaves(scope,node).flat_map do |leaf|
          if ExitSlice::Param===leaf
            [transfer(id,parameter_id(scope,leaf.name))]
          else
            throw :blocked,:cycle if leaf.equal?(node)
            values_for(id,leaf,scope,edges)
          end
        end
      when Prism::InstanceVariableReadNode,Prism::SelfNode
        throw :blocked,:scope unless scope && !scope[1] && @modules.dig(scope.first.delete_prefix("::"),"class")
        throw :blocked,:block_self if ResponseRoute.nodes(defs.fetch(scope).first).grep(Prism::BlockNode).any? do |block|
          ResponseRoute.nodes(block).include?(node)
        end
        if Prism::SelfNode===node
          @trace << :self_value
          return [scalar(scope.first)]
        end
        @trace << :stored
        @evidence.merge(%i[field_identity all_stores])
        [transfer(id,field(scope,node.name)),scalar("nil")]
      when Prism::CallNode then call_value(node,scope,edges)
      else throw :blocked,node.type
      end
    end

    def operand(id,call,params,param,edges)
      mapping = nominal_bindings(params,call.copy(block:nil))
      throw :blocked,:binding unless Hash===mapping
      mode,expr = mapping[param.name]
      throw :blocked,:shape unless expr && %i[actual default].include?(mode)
      default = mode==:default
      scope = default ? @formal_index.fetch(id).first : @contexts[call]
      @trace << mode
      @evidence << :operand_origin
      result = values_for(id,expr,scope,edges,default)
      throw :blocked,:empty if result.empty?
      @trace << :complete_operand
      result
    end
  end
end
