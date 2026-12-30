# frozen_string_literal: true

require_relative "entry_packets"
require_relative "writer_packets"

module Chain
  class OrderedSlice < ExitSlice
    def self.screen?(model,id)
      model.graph.rows.fetch(id,[]).any? { |e| %i[local_binding unknown_value complex_store].include?(e.stop) }
    end

    def initialize(body)
      @stores = ResponseRoute.nodes(body).grep(Prism::InstanceVariableWriteNode).map(&:name).uniq
      super
    end

    def forget(env)
      env&.merge(@stores.to_h { |k| [k,Set[:unknown]] })
    end

    def join(results)
      # A missing local starts as nil. A missing field can predate entry.
      super(results.map { |e,v| [e && forget({}).merge(e),v] })
    end

    def sequence(list,env)
      list.reduce(env) { |state,n| flow(n,state).first }
    end

    def walk(n,env)
      case n
      when Prism::CallNode
        before = n.receiver ? flow(n.receiver,env).first : env
        return [nil,Set.new] unless before
        after = sequence(n.arguments&.arguments || [],before)
        if Prism::BlockNode===n.block
          capture(n.block,after,n.block.location.start_offset) if after
        elsif n.block
          after = flow(n.block,after).first
        end
        after = forget(after)
        return join([[before,Set[:nil]],[after,Set[n]]]) if n.safe_navigation?
        [after,Set[n]]
      when Prism::ArrayNode,Prism::HashNode,Prism::KeywordHashNode
        [forget(sequence(n.elements,env)),Set[n]]
      when Prism::AssocNode
        [forget(sequence([n.key,n.value],env)),Set[n]]
      when Prism::InstanceVariableWriteNode
        state,terms = flow(n.value,env)
        [state&.merge(n.name=>terms),terms]
      when Prism::InstanceVariableReadNode
        [env,env.fetch(n.name,Set[n])]
      when Prism::BeginNode,Prism::CaseNode,Prism::MultiWriteNode,Prism::InstanceVariableOrWriteNode
        # These may invoke handlers, equality, coercion or setters.
        throw :unstructured if ResponseRoute.nodes(n).any? { |x| Prism::InstanceVariableReadNode===x }
        state,terms = super(n,forget(env))
        [forget(state),terms]
      when Prism::StatementsNode,Prism::ParenthesesNode,Prism::ElseNode,Prism::IfNode,Prism::UnlessNode,
           Prism::AndNode,Prism::OrNode,Prism::ReturnNode,Prism::LocalVariableReadNode,
           Prism::LocalVariableWriteNode,Prism::LocalVariableOrWriteNode,Prism::LocalVariableAndWriteNode
        super
      else
        return super if NominalSeeds::LITERALS.key?(n.type) || Prism::SelfNode===n
        state,terms = super(n,forget(env))
        [forget(state),terms]
      end
    end

    module Reads
      def local(node,ctx)
        @flows[ctx.last] ||= OrderedSlice.analyze(ctx.last)
        @needs << :ordered_slice
        events[@current] << :ordered_local
        super
      end

      def stored(node,ctx)
        return super unless Prism::InstanceVariableReadNode===node
        flow = @flows[ctx.last] ||= OrderedSlice.analyze(ctx.last)
        origins = flow&.values&.fetch(node,nil)
        return super unless origins && !origins.empty? && !origins.include?(node) && !origins.include?(:unknown)
        @needs << :ordered_slice
        events[@current] << :ordered_field
        origins.flat_map do |leaf|
          case leaf
          when ExitSlice::Param then incoming(leaf.name,ctx)
          when :nil then ["nil"]
          else value(leaf,ctx)
          end
        end
      end
    end

    class Returns < ChainResults
      include Reads
      def eligible?(id)
        super
        OrderedSlice.screen?(@model,id)
      end
      def required_evidence = :ordered_slice
    end

    class Fields < WriterPackets
      include Reads
      def collect(id)
        throw :stop,:outside unless OrderedSlice.screen?(@model,id)
        result = super
        throw :stop,:unused unless @needs.include?(:ordered_slice)
        result
      end
    end

    module InputReads
      def leaves(scope,expr)
        @flows[scope] ||= OrderedSlice.analyze(defs.fetch(scope).first)
        throw :blocked,:flow unless @flows[scope]
        @trace << :ordered_local
        @evidence << :ordered_slice
        super
      end

      def values_for(id,node,scope,edges,default=false)
        if !default && scope && (Prism::LocalVariableWriteNode===node || Prism::InstanceVariableReadNode===node)
          terms = leaves(scope,node)
          return super if terms.include?(node) || terms.include?(:unknown)
          return terms.flat_map do |leaf|
            next [transfer(id,parameter_id(scope,leaf.name))] if ExitSlice::Param===leaf
            values_for(id,leaf,scope,edges)
          end
        end
        super
      end
    end

    class Inputs < EntryPackets
      def collect(id)
        throw :blocked,:outside unless OrderedSlice.screen?(@model,id)
        result = super
        throw :blocked,:unused unless @evidence.include?(:ordered_slice)
        result
      end

      include InputReads
    end
  end
end
