# frozen_string_literal: true

require_relative "receiver_arms"

module Chain
  class TruthSlice < OrderedSlice
    # Only literal truthiness can exclude an origin. Never infer purity
    # from the spelling of a predicate or re-evaluate a send.
    def partition(env,terms,predicate)
      return [nil,nil] unless env
      yes,no = Set.new,Set.new
      terms.each do |term|
        if term==:nil || Prism::NilNode===term || Prism::FalseNode===term
          no << term
        elsif Prism::Node===term && (NominalSeeds::LITERALS.key?(term.type) ||
            Prism::ArrayNode===term || Prism::HashNode===term)
          yes << term
        else
          yes << term
          no << term
        end
      end
      [yes,no].map do |subset|
        next if subset.empty?
        state = env
        if Prism::LocalVariableReadNode===predicate && predicate.depth.zero? && !@captured_writes.include?(predicate.name)
          state = env.merge(predicate.name=>subset)
        end
        [state,subset]
      end
    end

    def walk(n,env)
      case n
      when Prism::IfNode,Prism::UnlessNode
        before,terms = flow(n.predicate,env)
        yes,no = partition(before,terms,n.predicate)
        yes,no = no,yes if Prism::UnlessNode===n
        other = Prism::IfNode===n ? n.subsequent : n.else_clause
        join([flow(n.statements,yes&.first),flow(other,no&.first)])
      when Prism::AndNode,Prism::OrNode
        before,terms = flow(n.left,env)
        yes,no = partition(before,terms,n.left)
        run,skip = Prism::AndNode===n ? [yes,no] : [no,yes]
        join([skip || [nil,Set.new],flow(n.right,run&.first)])
      when Prism::CallNode
        after,terms = super
        if n.attribute_write? && !n.block && (last=n.arguments&.arguments&.last) &&
            !%i[splat_node keyword_hash_node forwarding_arguments_node].include?(last.type)
          terms = values.fetch(last,Set[:unknown])
          terms = terms | Set[:nil] if n.safe_navigation?
        end
        [after,terms]
      else super
      end
    end

    module Origins
      def value(node,ctx)
        return super unless Prism::Node===node && %i[if_node unless_node and_node or_node local_variable_read_node
          local_variable_write_node instance_variable_write_node].include?(node.type)
        flow = @flows[ctx.last] ||= TruthSlice.analyze(ctx.last)
        terms = flow&.values&.fetch(node,nil)
        return super if !terms || terms.empty? || terms.include?(node)
        throw :stop,:unresolved_origin if terms.include?(:unknown)
        @needs << :truth_slice
        events[@current] << :projected
        terms.flat_map do |leaf|
          case leaf
          when :nil then ["nil"]
          when ExitSlice::Param then incoming(leaf.name,ctx)
          else value(leaf,ctx)
          end
        end
      end
    end

    class Returns < ReceiverArms::Returns
      include Origins
      def required_evidence = :truth_slice
    end

    class Fields < WriterPackets
      include OrderedSlice::Reads
      include Origins
      attr_accessor :cohort
      def collect(id)
        throw :stop,:outside unless cohort.include?(id)
        result = super
        throw :stop,:unused unless @needs.include?(:truth_slice)
        result
      end
    end

    class Inputs < EntryPackets
      attr_accessor :cohort
      def skip_entry?(id) = !cohort.include?(id)

      def leaves(scope,expr)
        @flows[scope] ||= TruthSlice.analyze(defs.fetch(scope).first)
        throw :blocked,:flow unless @flows[scope]
        @evidence << :truth_slice
        @trace << :projected
        super
      end

      def values_for(id,node,scope,edges,default=false)
        return super if default || !scope || !(Prism::Node===node) ||
          !%i[if_node unless_node and_node or_node local_variable_write_node instance_variable_write_node].include?(node.type)
        terms = leaves(scope,node)
        throw :blocked,:unresolved_origin if terms.include?(:unknown) || terms.include?(node)
        terms.flat_map do |leaf|
          next [transfer(id,parameter_id(scope,leaf.name))] if ExitSlice::Param===leaf
          values_for(id,leaf,scope,edges)
        end
      end
    end
  end
end
