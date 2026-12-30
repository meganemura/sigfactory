# frozen_string_literal: true

require_relative "chain_results"

module Chain
  # A completed store witnesses its operand even if the store's
  # implementation returns a different value. Keep the original cohort.
  class AssignmentResults < ChainResults
    KINDS = %i[instance_variable_write_node instance_variable_or_write_node local_variable_write_node].freeze

    def self.writer?(node)
      (Prism::CallNode===node && node.attribute_write?) ||
        %i[index_or_write_node index_and_write_node call_or_write_node call_and_write_node].include?(node.type)
    end

    def eligible?(id)
      super
      @targets.fetch(id,[]).any? { |_,d,_| ResponseRoute.nodes(d).any? { |n| KINDS.include?(n.type) || self.class.writer?(n) } }
    end

    def required_evidence = :assignment_value

    module Transfer
      def previous_read(node,ctx)
        if Prism::IndexOrWriteNode===node
          throw :stop,:index_block if node.block
          name,args = :[],node.arguments
        else
          name,args = node.read_name,nil
        end
        # Use the original receiver and argument nodes so their lexical
        # scopes and reaching definitions retain their identity.
        template = (@read_template ||= Prism.parse("obj.reader").value.statements.body.first)
        read = template.copy(name:name,receiver:node.receiver,arguments:args)
        send_result(read,ctx)
      end

      def mark(kind)
        events[@current] << kind
        @needs << :assignment_value
      end

      def send_result(node,ctx)
        return super unless node.attribute_write?
        rhs = node.arguments&.arguments&.last
        throw :stop,:shape unless rhs && !node.block && !(Prism::SplatNode===rhs)
        mark(:writer)
        values = value(rhs,ctx)
        node.safe_navigation? ? values+["nil"] : values
      end

      def stored_alias(node,ctx)
        key,host,eigen,_,body = ctx
        return unless !eigen && node.depth.zero? && host==key.first.delete_prefix("::") && @hosts[host]==[host]
        return unless @targets.fetch(method_id(key),[]).any? { |_,d,_| d.equal?(body) }
        return unless Prism::StatementsNode===body.body
        list = body.body.body
        return unless list.last.equal?(node) && list.size>=2
        store = list[-2]
        store = store.value if Prism::LocalVariableWriteNode===store && store.name==node.name &&
          Prism::InstanceVariableWriteNode===store.value
        return unless Prism::InstanceVariableWriteNode===store
        rhs = list[-2].equal?(store) ? store.value : list[-2]
        return unless (Prism::LocalVariableReadNode===rhs || Prism::LocalVariableWriteNode===rhs) &&
          rhs.name==node.name && rhs.depth.zero?
        return if ResponseRoute.nodes(body).grep(Prism::BlockNode).any? do |b|
          ResponseRoute.nodes(b).any? { |n| n.type.to_s.match?(/local_variable_.*(write|target)/) && n.name==node.name }
        end
        id = field(key,store.name)
        return unless opaque_source?(id) || @model.seeds.key?(id)
        mark(:alias)
        @needs.merge(%i[field_identity all_stores])
        product(id)
      end

      def local(node,ctx)
        bound = stored_alias(node,ctx)
        return bound if bound
        body = ctx.last
        flow = @flows.fetch(body) { @flows[body] = ExitSlice.analyze(body) }
        if flow && flow.values[node]&.any? { |v| v.respond_to?(:type) && v!=node }
          mark(:reaching)
        end
        super
      end

      def value(node,ctx)
        case node
        when Prism::InstanceVariableWriteNode,Prism::LocalVariableWriteNode
          mark(:direct)
          return value(node.value,ctx)
        when Prism::InstanceVariableOrWriteNode
          mark(:memo)
        when Prism::InstanceVariableAndWriteNode,Prism::CallAndWriteNode,
             Prism::IndexAndWriteNode,Prism::LocalVariableAndWriteNode
          mark(:and_store)
          return ["nil","false"]+value(node.value,ctx)
        when Prism::IndexOrWriteNode,Prism::CallOrWriteNode
          mark(:reader_or_store)
          old = previous_read(node,ctx)
          kept = old-["false","nil"]
          kept << "nil" if node.safe_navigation?
          return kept+value(node.value,ctx)
        when Prism::LocalVariableOrWriteNode
          mark(:or_store)
          body = ctx.last
          flow = @flows.fetch(body) { @flows[body] = ExitSlice.analyze(body) }
          leaves = flow&.values&.fetch(node,nil)
          throw :stop,:flow unless leaves && !leaves.empty?
          return leaves.flat_map do |term|
            case term
            when ExitSlice::Param then incoming(term.name,ctx)
            when :nil then ["nil"]
            when :unknown then throw :stop,:capture
            else value(term,ctx)
            end
          end
        end
        super
      end
    end
    include Transfer
  end
end
